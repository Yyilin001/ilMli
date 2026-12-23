part of '../workspace.dart';

class _MessageImage extends ConsumerWidget {
  const _MessageImage({
    super.key,
    required this.message,
    this.preview = false,
    this.imageOverride,
    this.imageIndex = 0,
  });
  final ChatMessage message;
  final bool preview;
  final ImageMessageData? imageOverride;
  final int imageIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allImages = message.images;
    if (!preview && imageOverride == null) {
      final hasCaption = message.text.isNotEmpty;
      final standalone = !hasCaption && message.replyToMessageId == null;
      if (allImages.length > 1 || hasCaption) {
        final imageStack = Column(
          key: allImages.length > 1
              ? ValueKey('multi-image-grid-${message.id}')
              : null,
          crossAxisAlignment:
              message.isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < allImages.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              GestureDetector(
                key: allImages.length > 1
                    ? ValueKey('multi-image-tile-${message.id}-$i')
                    : null,
                onTap: () =>
                    _showImagePreview(context, message, initialImageIndex: i),
                child: _buildSingleImage(
                  context,
                  ref,
                  allImages[i],
                  heroTag: allImages.length > 1
                      ? (message.conversationId, message.id, i)
                      : (message.conversationId, message.id),
                  standaloneRadius: standalone,
                ),
              ),
            ],
          ],
        );
        if (!hasCaption) return imageStack;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: message.isMine ? green : Colors.white,
            border: Border.all(color: message.isMine ? green : line),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: message.isMine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.text,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  color: message.isMine ? Colors.white : ink,
                ),
              ),
              const SizedBox(height: 6),
              imageStack,
            ],
          ),
        );
      }
    }
    return _buildSingleImage(
      context,
      ref,
      imageOverride ??
          (allImages.isNotEmpty
              ? allImages[imageIndex.clamp(0, allImages.length - 1)]
              : message.image!),
      heroTag: allImages.length > 1
          ? (message.conversationId, message.id, imageIndex)
          : (message.conversationId, message.id),
      standaloneRadius: true,
    );
  }

  Widget _buildSingleImage(
    BuildContext context,
    WidgetRef ref,
    ImageMessageData image, {
    required Object heroTag,
    bool standaloneRadius = true,
  }) {
    final isRemote =
        image.remoteMediaId != null &&
        image.roomId != null &&
        image.messageId != null;
    if (preview && isRemote) {
      return ValueListenableBuilder<int>(
        valueListenable: _RemoteImageMemoryCache.revision,
        builder: (context, _, _) => _buildSingleImageLayout(
          context,
          ref,
          image,
          isRemote: true,
          heroTag: heroTag,
          standaloneRadius: standaloneRadius,
        ),
      );
    }
    return _buildSingleImageLayout(
      context,
      ref,
      image,
      isRemote: isRemote,
      heroTag: heroTag,
      standaloneRadius: standaloneRadius,
    );
  }

  Widget _buildSingleImageLayout(
    BuildContext context,
    WidgetRef ref,
    ImageMessageData image, {
    required bool isRemote,
    required Object heroTag,
    required bool standaloneRadius,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final name = image.localFileName;

      // Align bubble & fullscreen preview geometry with iOS `ConversationImageLayout`
      // and `ConversationImageZoomView`:
      // - Fullscreen preview (remote): exact decoded pixel aspect ratio fitted
      //   edge-to-edge inside the full screen (`min(W/imgW, H/imgH)`), zero box-ratio
      //   mismatch so Hero push/pop never snaps between contain and cover.
      // - Chat bubble (remote): width = min(220, availW), height = clamp(80, 320),
      //   cornerRadius = 14 (standalone) / 10 (in-bubble), `BoxFit.cover`.
      final double width;
      final double height;
      if (preview && isRemote) {
        final ratio = _RemoteImageMemoryCache.resolveAspectRatio(
          image,
          forPreview: true,
        );
        final availW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final availH = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        var w = availW;
        var h = w / max(0.01, ratio);
        if (h > availH) {
          h = availH;
          w = h * ratio;
        }
        width = w;
        height = h;
      } else if (preview) {
        final ratio = image.aspectRatio;
        var w = constraints.maxWidth;
        if (constraints.hasBoundedHeight) {
          w = min(w, constraints.maxHeight * ratio);
        }
        width = w;
        height = width / max(0.01, ratio);
      } else if (isRemote) {
        final availW = constraints.maxWidth.isFinite
            ? max(1.0, constraints.maxWidth)
            : 220.0;
        width = min(220.0, availW);
        final ratio = _RemoteImageMemoryCache.resolveAspectRatio(image);
        final naturalHeight = width / max(0.01, ratio);
        final maxH = constraints.hasBoundedHeight
            ? min(320.0, max(1.0, constraints.maxHeight))
            : 320.0;
        final floorH = min(80.0, maxH);
        height = naturalHeight.clamp(floorH, maxH);
      } else {
        final ratio = image.aspectRatio.clamp(.65, 1.8);
        const maxWidth = 224.0;
        var w = min(maxWidth, constraints.maxWidth);
        if (ratio < 1) {
          w = min(w, maxWidth * .78);
        }
        if (constraints.hasBoundedHeight) {
          w = min(w, constraints.maxHeight * ratio);
        }
        width = w;
        height = width / ratio;
      }

      final density = MediaQuery.devicePixelRatioOf(context);
      final Widget content;
      if (isRemote) {
        content = _RemoteProgressiveImage(
          key: ValueKey(
            'remote-img-${image.remoteMediaId}-${preview ? "lg" : "sm"}',
          ),
          image: image,
          preview: preview,
        );
      } else if (name == null) {
        content = const Center(
          child: Icon(
            Icons.broken_image_outlined,
            semanticLabel: '图片无法显示',
            color: muted,
          ),
        );
      } else {
        final file = FileImage(ref.read(photoLibraryProvider).fileFor(name));
        final provider = preview
            ? ResizeImage(
                file,
                width: max(1, (constraints.maxWidth * density * 2).ceil()),
                height: max(1, (constraints.maxHeight * density * 2).ceil()),
                policy: ResizeImagePolicy.fit,
              )
            : ResizeImage.resizeIfNeeded(
                image.aspectRatio <= (width / max(1.0, height))
                    ? min(image.width, max(1, (width * density).ceil()))
                    : null,
                image.aspectRatio > (width / max(1.0, height))
                    ? min(image.height, max(1, (height * density).ceil()))
                    : null,
                file,
              );
        content = Image(
          image: provider,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          semanticLabel: preview ? '照片预览' : '聊天图片',
          errorBuilder: (_, _, _) => const Center(
            child: Icon(
              Icons.broken_image_outlined,
              semanticLabel: '图片无法显示',
              color: muted,
            ),
          ),
        );
      }
      return SizedBox(
        width: width,
        height: height,
        child: _PhotoHero(
          tag: heroTag,
          radius: preview ? 0 : (standaloneRadius ? (isRemote ? 14 : 16) : 10),
          child: content,
        ),
      );
    },
  );
}

/// Process-wide in-memory caches matching iOS `ThumbHashPlaceholderCache` and
/// `ReceiveRevealCompletionTracker` so scrolling or list rebuilds never flash.
abstract final class _RemoteImageMemoryCache {
  static final Map<String, File> resolvedFiles = <String, File>{};
  static final Set<String> completedReveals = <String>{};
  static final Set<String> originalLoaded = <String>{};
  static final Map<String, ui.Image> thumbHashImages = <String, ui.Image>{};
  static final Map<String, double> aspectRatios = <String, double>{};
  static final Map<String, double> decodedAspectRatios = <String, double>{};
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static String fileKey(String mediaId, bool preview) =>
      '$mediaId|${preview ? "lg" : "sm"}';

  static File? bestCachedFile(String mediaId) {
    final large = resolvedFiles[fileKey(mediaId, true)];
    if (large != null && large.existsSync()) return large;
    final small = resolvedFiles[fileKey(mediaId, false)];
    if (small != null && small.existsSync()) return small;
    return null;
  }

  static void notifyOriginalReady(String mediaId, File file) {
    resolvedFiles[fileKey(mediaId, true)] = file;
    originalLoaded.add(mediaId);
    completedReveals.add(mediaId);
    revision.value++;
  }

  /// Captures the exact EXIF-corrected display pixel aspect ratio of a decoded
  /// image via Flutter's `ImageProvider` cache (zero extra disk decode).
  static Future<void> recordDecodedDimensions(String mediaId, File file) async {
    if (decodedAspectRatios.containsKey(mediaId)) return;
    final completer = Completer<double?>();
    final stream = FileImage(file).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        final w = info.image.width;
        final h = info.image.height;
        stream.removeListener(listener);
        if (!completer.isCompleted) {
          completer.complete(w > 0 && h > 0 ? w / h : null);
        }
      },
      onError: (_, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    final ratio = await completer.future;
    if (ratio != null && ratio.isFinite && ratio > 0) {
      final previous = decodedAspectRatios[mediaId];
      decodedAspectRatios[mediaId] = ratio;
      if (previous == null || (previous - ratio).abs() > 0.002) {
        revision.value++;
      }
    }
  }

  /// Resolves the best known aspect ratio for [image]:
  /// - In fullscreen preview (`forPreview: true`): exact EXIF-corrected decoded
  ///   pixel ratio first so Hero push/pop never jumps between `contain` and `cover`.
  /// - In chat bubble (`forPreview: false`): server `pixelWidth/pixelHeight` ->
  ///   locked cached ratio -> ThumbHash float ratio -> decoded ratio -> 4:3
  ///   (matching iOS `ConversationImageLayout` so rows never jump mid-scroll).
  static double resolveAspectRatio(
    ImageMessageData image, {
    bool forPreview = false,
  }) {
    final mediaId = image.remoteMediaId;
    if (forPreview && mediaId != null) {
      final exact = decodedAspectRatios[mediaId];
      if (exact != null && exact > 0) return exact;
    }
    final isDefaultFallback = image.width == 1200 && image.height == 900;
    if (!isDefaultFallback && image.width > 0 && image.height > 0) {
      final ratio = image.width / image.height;
      if (mediaId != null) aspectRatios[mediaId] = ratio;
      return ratio;
    }
    if (!forPreview && mediaId != null) {
      final cached = aspectRatios[mediaId];
      if (cached != null && cached > 0) return cached;
    }
    final hash = image.thumbHashBytes;
    if (hash != null && hash.length >= 5) {
      final approx = ThumbHash.thumbHashToApproximateAspectRatio(hash);
      if (approx != null && approx.isFinite && approx > 0) {
        if (mediaId != null) aspectRatios.putIfAbsent(mediaId, () => approx);
        return approx;
      }
    }
    if (mediaId != null) {
      final exact = decodedAspectRatios[mediaId];
      if (exact != null && exact > 0) return exact;
    }
    return 4.0 / 3.0;
  }
}

class _RemoteProgressiveImage extends ConsumerStatefulWidget {
  const _RemoteProgressiveImage({
    super.key,
    required this.image,
    required this.preview,
  });

  final ImageMessageData image;
  final bool preview;

  @override
  ConsumerState<_RemoteProgressiveImage> createState() =>
      _RemoteProgressiveImageState();
}

class _RemoteProgressiveImageState extends ConsumerState<_RemoteProgressiveImage>
    with SingleTickerProviderStateMixin {
  ui.Image? _placeholderImage;
  ui.Image? _decodedFullImage;
  File? _file;
  double _revealProgress = 0.05;
  bool _failed = false;
  bool _imageReady = false;
  late final AnimationController _stage2Controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 360),
      )..addListener(() {
        if (mounted) {
          setState(() => _revealProgress = _stage2Controller.value);
        }
      });

  String get _cacheKey => _RemoteImageMemoryCache.fileKey(
    widget.image.remoteMediaId ?? '',
    true,
  );

  String? get _thumbHashKey {
    final hash = widget.image.thumbHashBytes;
    if (hash == null || hash.length < 5) return null;
    return base64Encode(hash);
  }

  @override
  void initState() {
    super.initState();
    _RemoteImageMemoryCache.revision.addListener(_onCacheRevision);
    // 1. Synchronous memory cache check: zero spinner, zero flash on scroll/rebuild!
    final mediaId = widget.image.remoteMediaId ?? '';
    final cachedLarge = _RemoteImageMemoryCache.resolvedFiles[
        _RemoteImageMemoryCache.fileKey(mediaId, true)];
    final cachedThumb = _RemoteImageMemoryCache.resolvedFiles[
        _RemoteImageMemoryCache.fileKey(mediaId, false)];
    final cachedFile = cachedLarge;
    final tKey = _thumbHashKey;
    if (tKey != null) {
      _placeholderImage = _RemoteImageMemoryCache.thumbHashImages[tKey];
    }
    if (cachedFile != null && cachedFile.existsSync()) {
      _file = cachedFile;
      _revealProgress = 1.0;
      _imageReady = true;
      if (mediaId.isNotEmpty &&
          !_RemoteImageMemoryCache.decodedAspectRatios.containsKey(mediaId)) {
        unawaited(
          _RemoteImageMemoryCache.recordDecodedDimensions(mediaId, cachedFile),
        );
      }
      return;
    }

    // If only a 320px thumbnail is cached, display it immediately while
    // upgrading to `.large` (1280px) in the background (matching iOS).
    if (cachedThumb != null && cachedThumb.existsSync()) {
      _file = cachedThumb;
      _revealProgress = 1.0;
      _imageReady = true;
      if (mediaId.isNotEmpty &&
          !_RemoteImageMemoryCache.decodedAspectRatios.containsKey(mediaId)) {
        unawaited(
          _RemoteImageMemoryCache.recordDecodedDimensions(mediaId, cachedThumb),
        );
      }
      unawaited(_downloadAndDecode());
      return;
    }

    if (_RemoteImageMemoryCache.completedReveals.contains(
      widget.image.remoteMediaId,
    )) {
      _revealProgress = 1.0;
    }

    if (_placeholderImage == null) {
      unawaited(_decodePlaceholder());
    }
    unawaited(_downloadAndDecode());
  }

  void _onCacheRevision() {
    if (!mounted) return;
    final mediaId = widget.image.remoteMediaId;
    if (mediaId == null) return;
    final updated = _RemoteImageMemoryCache.bestCachedFile(mediaId);
    if (updated != null && updated.path != _file?.path) {
      setState(() {
        _file = updated;
        _revealProgress = 1.0;
        _imageReady = true;
        _failed = false;
      });
    }
  }

  Future<void> _decodePlaceholder() async {
    final hash = widget.image.thumbHashBytes;
    final tKey = _thumbHashKey;
    if (hash == null || hash.length < 5 || tKey == null) return;
    try {
      final decoded = ThumbHash.thumbHashToRgba(hash);
      if (decoded == null) return;
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        decoded.rgba,
        decoded.width,
        decoded.height,
        ui.PixelFormat.rgba8888,
        completer.complete,
      );
      final img = await completer.future;
      _RemoteImageMemoryCache.thumbHashImages[tKey] = img;
      if (mounted) {
        setState(() => _placeholderImage = img);
      }
    } catch (_) {
      // Ignore invalid ThumbHash bytes.
    }
  }

  Future<void> _downloadAndDecode() async {
    final remoteMediaId = widget.image.remoteMediaId;
    final roomId = widget.image.roomId;
    final messageId = widget.image.messageId;
    if (remoteMediaId == null || roomId == null || messageId == null) return;

    final alreadyRevealed =
        _RemoteImageMemoryCache.completedReveals.contains(remoteMediaId);
    final startWatch = Stopwatch()..start();
    try {
      final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
      if (mediaService == null || !mounted) return;
      final file = await mediaService.downloadMediaToCache(
        mediaId: MediaId(remoteMediaId),
        roomId: RoomId(roomId),
        messageId: MessageId(messageId),
        tier: MediaCacheTier.large,
        contentType: widget.image.contentType,
        onProgress: alreadyRevealed
            ? null
            : (received, total) {
                if (!mounted) return;
                final mapped = TwoStageRevealProgressMath.stage1ByteProgress(
                  receivedBytes: received,
                  expectedBytes: total,
                  previous: _revealProgress,
                );
                if (mapped > _revealProgress + 0.02) {
                  setState(() => _revealProgress = mapped);
                }
              },
      );
      if (!mounted) return;
      _RemoteImageMemoryCache.resolvedFiles[_cacheKey] = file;
      final fastHit = alreadyRevealed || startWatch.elapsedMilliseconds < 180;

      // Precache ImageProvider BEFORE ending reveal so there is zero white flash!
      if (mounted) {
        try {
          await precacheImage(FileImage(file), context);
        } catch (_) {
          // Proceed even if precache skips in headless tests.
        }
      }
      if (!mounted) return;
      unawaited(
        _RemoteImageMemoryCache.recordDecodedDimensions(remoteMediaId, file),
      );

      if (fastHit || widget.preview) {
        _RemoteImageMemoryCache.completedReveals.add(remoteMediaId);
        setState(() {
          _file = file;
          _revealProgress = 1.0;
          _imageReady = true;
          _failed = false;
        });
        return;
      }

      // Decode ui.Image once for the smooth stage-2 GPU pixel reveal.
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _file = file;
        _decodedFullImage = frame.image;
        _imageReady = true;
        _failed = false;
      });
      final from = _revealProgress.clamp(0.45, 0.95);
      _stage2Controller.value = from;
      await _stage2Controller.animateTo(1.0, curve: Curves.easeOutCubic);
      _RemoteImageMemoryCache.completedReveals.add(remoteMediaId);
    } catch (_) {
      if (mounted) {
        setState(() {
          // Keep showing the cached thumbnail if `.large` fails in preview.
          if (_file == null) _failed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _RemoteImageMemoryCache.revision.removeListener(_onCacheRevision);
    _stage2Controller.dispose();
    // Do NOT dispose `_placeholderImage` because it is shared in `_RemoteImageMemoryCache.thumbHashImages`.
    _decodedFullImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    final mediaId = widget.image.remoteMediaId;
    final hasExactPreviewRatio =
        widget.preview &&
        mediaId != null &&
        _RemoteImageMemoryCache.decodedAspectRatios.containsKey(mediaId);
    final fit = widget.preview
        ? (hasExactPreviewRatio ? BoxFit.cover : BoxFit.contain)
        : BoxFit.cover;
    final placeholder = _placeholderImage;

    // Once reveal is complete and file is ready, render pure Image.file directly
    // (never wrap chrome/buttons inside Hero so push/pop flight stays spotless).
    if (_imageReady && file != null && _revealProgress >= 0.999) {
      return Image.file(
        file,
        fit: fit,
        gaplessPlayback: true,
        semanticLabel: widget.preview ? '照片预览' : '聊天图片',
      );
    }

    // Layered stack: ThumbHash / subtle neutral base underneath, smooth pixel reveal on top.
    return Stack(
      fit: StackFit.expand,
      children: [
        if (placeholder != null)
          RawImage(image: placeholder, fit: fit)
        else
          const ColoredBox(color: Color(0xFFEAF0ED)),
        if (file != null)
          Image.file(
            file,
            fit: fit,
            gaplessPlayback: true,
            semanticLabel: widget.preview ? '照片预览' : '聊天图片',
          ),
        if (!widget.preview && (_decodedFullImage != null || placeholder != null))
          ProgressivePixelReveal(
            progress: _revealProgress,
            shaderImage: _decodedFullImage ?? placeholder,
            child: file != null
                ? Image.file(
                    file,
                    fit: fit,
                    gaplessPlayback: true,
                    semanticLabel: '聊天图片',
                  )
                : const SizedBox.shrink(),
          ),
        if (_failed)
          Center(
            child: IconButton(
              tooltip: '重试加载图片',
              onPressed: () {
                setState(() => _failed = false);
                unawaited(_downloadAndDecode());
              },
              icon: const Icon(Icons.refresh_rounded, color: Colors.white),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black45,
              ),
            ),
          )
        else if (file == null && placeholder == null)
          const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: green,
              ),
            ),
          ),
      ],
    );
  }
}

class _PhotoHero extends StatelessWidget {
  const _PhotoHero({
    required this.tag,
    required this.radius,
    required this.child,
  });
  final Object tag;
  final double radius;
  final Widget child;
  @override
  Widget build(BuildContext context) => Hero(
    tag: tag,
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    flightShuttleBuilder: _imageFlight,
    child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: child),
  );
}

// Keep the decoded thumbnail visible until the larger image has its first frame.
Widget _imageFlight(
  BuildContext context,
  Animation<double> animation,
  HeroFlightDirection direction,
  BuildContext from,
  BuildContext to,
) {
  final push = direction == HeroFlightDirection.push;
  final thumb = ((push ? from : to).widget as Hero).child as ClipRRect;
  final large = ((push ? to : from).widget as Hero).child as ClipRRect;
  final full = large.child!;
  final Widget child;
  if (full is Image) {
    child = Image(
      image: full.image,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => thumb.child!,
      frameBuilder: (_, image, frame, _) =>
          frame == null ? thumb.child! : image,
    );
  } else if (full is _RemoteProgressiveImage) {
    final mediaId = full.image.remoteMediaId;
    final cachedFile = mediaId != null
        ? _RemoteImageMemoryCache.bestCachedFile(mediaId)
        : null;
    if (cachedFile != null) {
      child = Image.file(
        cachedFile,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    } else {
      child = full;
    }
  } else {
    child = full;
  }
  return AnimatedBuilder(
    animation: animation,
    child: Material(type: MaterialType.transparency, child: child),
    builder: (_, child) => ClipRRect(
      key: const Key('message-image-flight'),
      borderRadius: BorderRadiusGeometry.lerp(
        thumb.borderRadius,
        large.borderRadius,
        animation.value,
      )!,
      child: child,
    ),
  );
}

void _showImagePreview(
  BuildContext context,
  ChatMessage message, {
  int initialImageIndex = 0,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final timeline = container
      .read(timelineStoreProvider(message.conversationId))
      .value;
  final pictures = timeline.reversed
      .where((m) => m.type == MessageType.image)
      .toList();
  final entries = <({ChatMessage message, ImageMessageData image, int indexInMessage})>[];
  var targetIndex = -1;
  final sourceMessages =
      pictures.any((m) => m.id == message.id) ? pictures : [message];
  for (final msg in sourceMessages) {
    final imgs = msg.images;
    for (var i = 0; i < imgs.length; i++) {
      if (msg.id == message.id && i == initialImageIndex) {
        targetIndex = entries.length;
      }
      entries.add((message: msg, image: imgs[i], indexInMessage: i));
    }
  }
  if (entries.isEmpty) return;
  final clampedStart = targetIndex < 0 ? 0 : targetIndex;
  _openPhotoGallery(
    context,
    name: '/image/${message.id}',
    count: entries.length,
    initialIndex: clampedStart,
    buildPhoto: (_, i) => _MessageImage(
      message: entries[i].message,
      imageOverride: entries[i].image,
      imageIndex: entries[i].indexInMessage,
      preview: true,
    ),
    topActionsBuilder: (_, i) => _SharePreviewIconButton(
      image: entries[i].image,
    ),
    controlsBuilder: (_, i) => _ViewOriginalPill(
      key: ValueKey('preview-controls-${entries[i].message.id}-${entries[i].indexInMessage}'),
      image: entries[i].image,
    ),
  );
}

/// iOS-aligned bottom floating translucent pill (`查看原图 · 1.2 MB`) rendered
/// OUTSIDE `_PhotoHero` so it fades cleanly with chrome and never flies in Hero.
class _ViewOriginalPill extends ConsumerStatefulWidget {
  const _ViewOriginalPill({super.key, required this.image});
  final ImageMessageData image;

  @override
  ConsumerState<_ViewOriginalPill> createState() => _ViewOriginalPillState();
}

class _ViewOriginalPillState extends ConsumerState<_ViewOriginalPill> {
  bool _loadingOriginal = false;
  double _originalProgress = 0;

  bool get _isRemote =>
      widget.image.remoteMediaId != null &&
      widget.image.roomId != null &&
      widget.image.messageId != null;

  bool get _originalLoaded {
    final id = widget.image.remoteMediaId;
    return id != null && _RemoteImageMemoryCache.originalLoaded.contains(id);
  }

  String _originalSizeLabel() {
    final b = widget.image.byteCount;
    if (b <= 0) return '查看原图';
    if (b < 1024 * 1024) return '查看原图 · ${(b / 1024).toStringAsFixed(0)} KB';
    return '查看原图 · ${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _loadOriginal() async {
    if (_loadingOriginal || _originalLoaded || !_isRemote) return;
    final mediaId = widget.image.remoteMediaId!;
    final roomId = widget.image.roomId!;
    final messageId = widget.image.messageId!;
    setState(() {
      _loadingOriginal = true;
      _originalProgress = 0;
    });
    try {
      final mediaService = await ref.read(imMediaRemoteServiceProvider.future);
      if (mediaService == null || !mounted) return;
      final file = await mediaService.downloadMediaToCache(
        mediaId: MediaId(mediaId),
        roomId: RoomId(roomId),
        messageId: MessageId(messageId),
        tier: MediaCacheTier.original,
        contentType: widget.image.contentType,
        onProgress: (received, total) {
          if (!mounted || total <= 0) return;
          setState(() => _originalProgress = (received / total).clamp(0.0, 1.0));
        },
      );
      if (mounted) {
        try {
          await precacheImage(FileImage(file), context);
        } catch (_) {}
      }
      if (!mounted) return;
      await _RemoteImageMemoryCache.recordDecodedDimensions(mediaId, file);
      _RemoteImageMemoryCache.notifyOriginalReady(mediaId, file);
      if (mounted) setState(() => _loadingOriginal = false);
    } catch (_) {
      if (mounted) setState(() => _loadingOriginal = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isRemote || _originalLoaded) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 36),
      child: Material(
        color: Colors.black.withValues(alpha: 0.7),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('view-original-image-btn'),
          onTap: _loadingOriginal ? null : _loadOriginal,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_loadingOriginal)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(
                    Icons.arrow_circle_down_outlined,
                    size: 16,
                    color: Colors.white,
                  ),
                const SizedBox(width: 6),
                Text(
                  _loadingOriginal
                      ? '正在读取原图 ${(_originalProgress * 100).round()}%'
                      : _originalSizeLabel(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SharePreviewIconButton extends ConsumerStatefulWidget {
  const _SharePreviewIconButton({required this.image});
  final ImageMessageData image;

  @override
  ConsumerState<_SharePreviewIconButton> createState() =>
      _SharePreviewIconButtonState();
}

class _SharePreviewIconButtonState
    extends ConsumerState<_SharePreviewIconButton> {
  bool _busy = false;

  Future<void> _shareOrSave() async {
    if (_busy) return;
    final img = widget.image;
    setState(() => _busy = true);
    try {
      String? filePath;
      if (img.localFileName != null && File(img.localFileName!).existsSync()) {
        filePath = img.localFileName;
      }
      if (filePath == null &&
          img.remoteMediaId != null &&
          img.roomId != null &&
          img.messageId != null) {
        final media = await ref.read(imMediaRemoteServiceProvider.future);
        if (media != null) {
          final file = await media.downloadMediaToCache(
            mediaId: MediaId(img.remoteMediaId!),
            roomId: RoomId(img.roomId!),
            messageId: MessageId(img.messageId!),
          );
          filePath = file.path;
        }
      }
      if (filePath != null && File(filePath).existsSync()) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(filePath)]),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('导出图片失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = widget.image;
    if (img.localFileName == null && img.remoteMediaId == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.white.withValues(alpha: 0.16),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          key: const Key('image-preview-share-save'),
          tooltip: '保存 / 分享',
          onPressed: _busy ? null : _shareOrSave,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(
                  Icons.ios_share_rounded,
                  size: 20,
                  color: Colors.white,
                ),
        ),
      ),
    );
  }
}

Future<void> _openPhotoGallery(
  BuildContext context, {
  required String name,
  required int count,
  required int initialIndex,
  required IndexedWidgetBuilder buildPhoto,
  String title = '图片',
  Widget? controls,
  IndexedWidgetBuilder? controlsBuilder,
  IndexedWidgetBuilder? topActionsBuilder,
}) {
  final reducedMotion = MediaQuery.disableAnimationsOf(context);
  final route = PageRouteBuilder<void>(
    settings: RouteSettings(name: name),
    opaque: false,
    transitionDuration: Duration(milliseconds: reducedMotion ? 0 : 360),
    reverseTransitionDuration: Duration(milliseconds: reducedMotion ? 0 : 300),
    pageBuilder: (_, _, _) => HeroMode(
      enabled: !reducedMotion,
      child: _MessageGallery(
        count: count,
        initialIndex: initialIndex,
        buildPhoto: buildPhoto,
        title: title,
        controls: controls,
        controlsBuilder: controlsBuilder,
        topActionsBuilder: topActionsBuilder,
      ),
    ),
    transitionsBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: child,
    ),
  );
  Navigator.of(context, rootNavigator: true).push(route);
  return route.completed;
}

class _MessageGallery extends ConsumerStatefulWidget {
  const _MessageGallery({
    required this.count,
    required this.initialIndex,
    required this.buildPhoto,
    required this.title,
    this.controls,
    this.controlsBuilder,
    this.topActionsBuilder,
  });
  final int count;
  final IndexedWidgetBuilder buildPhoto;
  final String title;
  final Widget? controls;
  final IndexedWidgetBuilder? controlsBuilder;
  final IndexedWidgetBuilder? topActionsBuilder;
  final int initialIndex;

  @override
  ConsumerState<_MessageGallery> createState() => _MessageGalleryState();
}

class _MessageGalleryState extends ConsumerState<_MessageGallery>
    with TickerProviderStateMixin {
  late int index = widget.initialIndex;
  late final pages = PageController(initialPage: index, keepPage: false);
  Drag? pageDrag;
  Axis? swipeAxis;
  final transform = TransformationController();
  final zoomTween = Matrix4Tween();
  late final AnimationController zoomAnimation =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
      )..addListener(() {
        transform.value = zoomTween.transform(
          Curves.easeOutCubic.transform(zoomAnimation.value),
        );
      });
  final pull = ValueNotifier(Offset.zero);
  Offset settleFrom = Offset.zero;
  Offset pullAnchor = Offset.zero;
  bool cancelled = false;
  late final AnimationController settle =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
      )..addListener(() {
        pull.value =
            settleFrom * (1 - Curves.easeOutCubic.transform(settle.value));
      });

  void restorePull() {
    if (pull.value == Offset.zero) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      pull.value = Offset.zero;
    } else {
      settleFrom = pull.value;
      settle.forward(from: 0);
    }
  }

  Offset tapPosition = Offset.zero;
  Offset swipeStart = Offset.zero;
  Offset swipeDelta = Offset.zero;
  bool canSwipe = false;

  bool get fitted => transform.value.getMaxScaleOnAxis() <= 1.001;

  void move(int step) {
    final next = index + step;
    if (next < 0 || next >= widget.count) return;
    zoomAnimation.stop();
    transform.value = Matrix4.identity();
    if (MediaQuery.disableAnimationsOf(context)) {
      pages.jumpToPage(next);
    } else {
      pages.animateToPage(
        next,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void startInteraction(ScaleStartDetails details) {
    zoomAnimation.stop();
    if (details.pointerCount > 1 && pages.page != index.toDouble()) {
      pages.jumpToPage(index);
    }
    settle.stop();
    if (details.pointerCount > 1) pull.value = Offset.zero;
    cancelled = false;
    swipeStart = details.localFocalPoint - pull.value;
    if (pull.value == Offset.zero) pullAnchor = swipeStart;
    swipeDelta = Offset.zero;
    swipeAxis = pull.value == Offset.zero ? null : Axis.vertical;
    canSwipe = fitted && details.pointerCount == 1;
  }

  void updateInteraction(ScaleUpdateDetails details) {
    if (!fitted || details.pointerCount != 1 || details.scale != 1) {
      canSwipe = false;
      pageDrag?.cancel();
      if (pull.value != Offset.zero) restorePull();
      return;
    }
    if (!canSwipe) return;
    final previous = swipeDelta;
    swipeDelta = details.localFocalPoint - swipeStart;
    if (swipeAxis == null) {
      if (swipeDelta.distance < 4) return;
      swipeAxis = swipeDelta.dx.abs() > swipeDelta.dy.abs()
          ? Axis.horizontal
          : Axis.vertical;
    }
    if (swipeAxis == Axis.vertical) {
      pull.value = swipeDelta.dy > 0 ? swipeDelta : Offset.zero;
      return;
    }
    if (widget.count < 2) return;

    // Forward one-finger movement to Flutter's pager. Keeping a single scale
    // recognizer lets a pinch and a zoomed pan stay with InteractiveViewer.
    final delta = pageDrag == null
        ? swipeDelta.dx
        : swipeDelta.dx - previous.dx;
    pageDrag ??= pages.position.drag(
      DragStartDetails(
        globalPosition: details.focalPoint,
        sourceTimeStamp: details.sourceTimeStamp,
      ),
      () => pageDrag = null,
    );
    pageDrag!.update(
      DragUpdateDetails(
        globalPosition: details.focalPoint,
        sourceTimeStamp: details.sourceTimeStamp,
        delta: Offset(delta, 0),
        primaryDelta: delta,
      ),
    );
  }

  void endInteraction(ScaleEndDetails details) {
    final drag = pageDrag;
    if (drag != null) {
      final velocity = details.pointerCount == 0
          ? details.velocity.pixelsPerSecond.dx
          : 0.0;
      drag.end(
        DragEndDetails(
          velocity: Velocity(pixelsPerSecond: Offset(velocity, 0)),
          primaryVelocity: velocity,
        ),
      );
    } else if (pull.value.dy > 0) {
      if (canSwipe && fitted && !cancelled && details.pointerCount == 0) {
        Navigator.pop(context);
      } else {
        restorePull();
      }
    }
    canSwipe = false;
  }

  void toggleZoom() {
    final zoomIn = zoomAnimation.isAnimating
        ? zoomTween.end!.isIdentity()
        : fitted;
    final target = zoomIn
        ? (Matrix4.identity()
            ..translateByDouble(-tapPosition.dx, -tapPosition.dy, 0, 1)
            ..scaleByDouble(2, 2, 1, 1))
        : Matrix4.identity();
    zoomAnimation.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      transform.value = target;
      return;
    }
    zoomTween
      ..begin = transform.value
      ..end = target;
    zoomAnimation.forward(from: 0);
  }

  @override
  void dispose() {
    settle.dispose();
    pull.dispose();
    pages.dispose();
    zoomAnimation.dispose();
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final distance = MediaQuery.sizeOf(context).height * .65;
    double progress(Offset delta) => (delta.dy / distance).clamp(0.0, 1.0);
    return ValueListenableBuilder<Offset>(
      valueListenable: pull,
      child: Listener(
        onPointerCancel: (_) => cancelled = true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(context),
          onDoubleTapDown: (details) => tapPosition = details.localPosition,
          onDoubleTap: toggleZoom,
          child: InteractiveViewer(
            clipBehavior: Clip.none,
            transformationController: transform,
            minScale: 1,
            maxScale: 4,
            trackpadScrollCausesScale: true,
            onInteractionStart: startInteraction,
            onInteractionUpdate: updateInteraction,
            onInteractionEnd: endInteraction,
            child: ValueListenableBuilder<Offset>(
              valueListenable: pull,
              builder: (context, delta, child) {
                final scale = 1 - .45 * progress(delta);
                return Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(
                      delta.dx + pullAnchor.dx * (1 - scale),
                      delta.dy + pullAnchor.dy * (1 - scale),
                      0,
                      1,
                    )
                    ..scaleByDouble(scale, scale, 1, 1),
                  child: child,
                );
              },
              child: PageView.builder(
                key: const Key('gallery-pages'),
                controller: pages,
                physics: const NeverScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                onPageChanged: (page) => setState(() => index = page),
                itemCount: count,
                itemBuilder: (context, page) {
                  return HeroMode(
                    enabled:
                        page == index &&
                        !MediaQuery.disableAnimationsOf(context),
                    child: Center(child: widget.buildPhoto(context, page)),
                  );
                },
              ),
            ),
          ),
        ),
      ),
      builder: (context, delta, viewer) {
        final fraction = progress(delta);
        final chrome = 1 - (fraction * 2.5).clamp(0.0, 1.0);
        final isWide = MediaQuery.sizeOf(context).width >= 720;
        final showNavArrows = count > 1 && isWide;
        // Full-bleed edge-to-edge black canvas matching iOS `ZoomableConversationImage`:
        // image fills the entire screen behind floating transparent top/bottom chrome.
        return Scaffold(
          key: const Key('image-preview'),
          backgroundColor: Colors.black.withValues(alpha: 1 - fraction * .9),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: viewer!),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: chrome < 0.05,
                  child: Opacity(
                    opacity: chrome,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x66000000), Color(0x00000000)],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: SizedBox(
                          height: kToolbarHeight,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                count == 1
                                    ? widget.title
                                    : '${index + 1} / $count',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              Positioned(
                                right: 12,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (widget.topActionsBuilder != null)
                                      widget.topActionsBuilder!(context, index),
                                    Material(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      shape: const CircleBorder(),
                                      clipBehavior: Clip.antiAlias,
                                      child: IconButton(
                                        key: const Key('close-image-preview'),
                                        tooltip: '关闭',
                                        onPressed: () => Navigator.pop(context),
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 20,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: chrome < 0.05,
                  child: Opacity(
                    opacity: chrome,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.controlsBuilder != null)
                            widget.controlsBuilder!(context, index)
                          else if (widget.controls != null)
                            widget.controls!,
                          if (showNavArrows)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  tooltip: '上一张',
                                  onPressed: index > 0 ? () => move(-1) : null,
                                  color: Colors.white,
                                  disabledColor: Colors.white30,
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                const SizedBox(width: 24),
                                IconButton(
                                  tooltip: '下一张',
                                  onPressed: index + 1 < count
                                      ? () => move(1)
                                      : null,
                                  color: Colors.white,
                                  disabledColor: Colors.white30,
                                  icon: const Icon(Icons.chevron_right),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AttachmentPanel extends ConsumerWidget {
  const _AttachmentPanel({
    required this.onPick,
    this.onStartCall,
    this.onPickVideo,
    this.onPickFile,
    this.onMention,
  });
  final ValueChanged<ImageSource> onPick;
  final ValueChanged<CallKind>? onStartCall;
  final VoidCallback? onPickVideo;
  final VoidCallback? onPickFile;
  final VoidCallback? onMention;

  /// Deterministic compact height matching iOS `ComposerOptionsTray.fixedHeight`:
  /// 1 row = 105px, 2 rows = 200px (zero wasted bottom whitespace).
  static double fixedHeight({
    required bool supportsCamera,
    required bool hasVideo,
    required bool hasFile,
    required bool hasMention,
    required bool hasCall,
  }) {
    var count = 1; // 相册
    if (supportsCamera) count += 1;
    if (hasVideo) count += 1;
    if (hasFile) count += 1;
    if (hasMention) count += 1;
    if (hasCall) count += 2;
    final rows = max(1, (count + 3) ~/ 4);
    return rows == 1 ? 105.0 : 200.0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supportsCamera = ref.watch(photoLibraryProvider).supportsCamera;
    final tiles = <Widget>[
      _AttachmentTile(source: ImageSource.gallery, onPick: onPick),
      if (supportsCamera)
        _AttachmentTile(source: ImageSource.camera, onPick: onPick),
      if (onPickVideo != null)
        _AttachmentActionTile(
          tileKey: const Key('pick-video-tile'),
          icon: Icons.video_library_outlined,
          tint: const Color(0xFF4F46E5),
          label: '视频',
          onTap: onPickVideo!,
        ),
      if (onPickFile != null)
        _AttachmentActionTile(
          tileKey: const Key('pick-file-tile'),
          icon: Icons.insert_drive_file_outlined,
          tint: const Color(0xFFA86B18),
          label: '文件',
          onTap: onPickFile!,
        ),
      if (onMention != null)
        _AttachmentActionTile(
          tileKey: const Key('pick-mention-tile'),
          icon: Icons.alternate_email_rounded,
          tint: const Color(0xFF237D76),
          label: '提及成员',
          onTap: onMention!,
        ),
      if (onStartCall != null) ...[
        _AttachmentActionTile(
          tileKey: const Key('start-audio-call'),
          icon: Icons.call_rounded,
          tint: const Color(0xFF328252),
          label: '语音通话',
          onTap: () => onStartCall!(CallKind.audio),
        ),
        _AttachmentActionTile(
          tileKey: const Key('start-video-call'),
          icon: Icons.videocam_rounded,
          tint: const Color(0xFF57718F),
          label: '视频通话',
          onTap: () => onStartCall!(CallKind.video),
        ),
      ],
    ];
    return Container(
      key: const Key('attachment-panel'),
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB), width: 0.5)),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: LayoutBuilder(
          builder: (_, constraints) {
            const spacing = 12.0;
            final tileWidth = max(
              64.0,
              (constraints.maxWidth - spacing * 3) / 4,
            );
            return Wrap(
              spacing: spacing,
              runSpacing: 16,
              children: [
                for (final tile in tiles)
                  SizedBox(width: tileWidth, child: tile),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ComposerOptionTile extends StatefulWidget {
  const _ComposerOptionTile({
    required this.tileKey,
    required this.icon,
    required this.tint,
    required this.label,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final Color tint;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ComposerOptionTile> createState() => _ComposerOptionTileState();
}

class _ComposerOptionTileState extends State<_ComposerOptionTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: widget.tileKey,
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _pressed ? 0.78 : 1.0,
          duration: const Duration(milliseconds: 140),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0x14767680),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: const Color(0x12000000),
                    width: 0.5,
                  ),
                ),
                child: Icon(widget.icon, color: widget.tint, size: 24),
              ),
              const SizedBox(height: 7),
              SizedBox(
                height: 16,
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF374151),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachmentActionTile extends StatelessWidget {
  const _AttachmentActionTile({
    required this.tileKey,
    required this.icon,
    required this.tint,
    required this.label,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final Color tint;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _ComposerOptionTile(
      tileKey: tileKey,
      icon: icon,
      tint: tint,
      label: label,
      onTap: onTap,
    );
  }
}

class _EmojiPickerPanel extends ConsumerStatefulWidget {
  const _EmojiPickerPanel({
    required this.onSelect,
    this.onSendStickerBytes,
    this.height,
    this.bottomInset = 0,
  });

  final ValueChanged<String> onSelect;
  final ValueChanged<Uint8List>? onSendStickerBytes;
  final double? height;
  final double bottomInset;

  @override
  ConsumerState<_EmojiPickerPanel> createState() => _EmojiPickerPanelState();
}

class _EmojiPickerPanelState extends ConsumerState<_EmojiPickerPanel> {
  static const List<String> _emojis = [
    '😀', '😂', '🥹', '😍', '🥰', '😎', '🤔', '🫡',
    '😊', '😁', '😆', '🤣', '😉', '😋', '😜', '🤪',
    '👍', '👏', '🙏', '🤝', '❤️', '🔥', '✨', '🎉',
    '💯', '👌', '🙌', '🥳', '😴', '😮', '😢', '😅',
    '😭', '😤', '🤯', '😱', '🤗', '🤭', '🤫', '🫠',
    '💪', '✌️', '🫶', '💖', '🌹', '🎁', '🎂', '🍻',
    '💡', '📌', '✅', '🚀', '☕', '🌟', '🎵', '🌈',
  ];

  int _tab = 0; // 0 = emoji, 1 = custom stickers
  bool _loadingStickers = false;
  bool _loadedStickers = false;
  List<AccountStickerSummary> _stickers = const <AccountStickerSummary>[];
  final Map<String, Uint8List> _stickerBytes = <String, Uint8List>{};

  Future<void> _ensureStickersLoaded() async {
    if (_loadedStickers || _loadingStickers) return;
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) {
      setState(() => _loadedStickers = true);
      return;
    }
    setState(() => _loadingStickers = true);
    try {
      final list = await settings.listStickers();
      if (!mounted) return;
      setState(() {
        _stickers = list;
        _loadedStickers = true;
        _loadingStickers = false;
      });
      for (final s in list.take(24)) {
        if (_stickerBytes.containsKey(s.stickerId)) continue;
        unawaited(_fetchStickerBytes(settings, s.stickerId));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadedStickers = true;
          _loadingStickers = false;
        });
      }
    }
  }

  Future<void> _fetchStickerBytes(
    ImAccountSettingsClient settings,
    String stickerId,
  ) async {
    final data = await settings.downloadStickerBytes(stickerId);
    if (data != null && mounted) {
      setState(() => _stickerBytes[stickerId] = data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showStickerTab = widget.onSendStickerBytes != null;
    return Container(
      key: const Key('emoji-picker-panel'),
      width: double.infinity,
      height: widget.height ?? (showStickerTab ? 260 : 228),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB), width: 0.5)),
      ),
      child: Column(
        children: [
          if (showStickerTab)
            Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE5E7EB), width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('常用表情', style: TextStyle(fontSize: 12)),
                    selected: _tab == 0,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: const Key('emoji-panel-stickers-tab'),
                    label: const Text('我的贴纸', style: TextStyle(fontSize: 12)),
                    selected: _tab == 1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _tab = 1);
                      unawaited(_ensureStickersLoaded());
                    },
                  ),
                ],
              ),
            ),
          Expanded(
            child: _tab == 0
                ? GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      10,
                      12,
                      12 + widget.bottomInset,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 8,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                    itemCount: _emojis.length,
                    itemBuilder: (_, index) {
                      final emoji = _emojis[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => widget.onSelect(emoji),
                        child: Center(
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      );
                    },
                  )
                : _loadingStickers
                ? const Center(child: CircularProgressIndicator(color: green))
                : _stickers.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: widget.bottomInset),
                      child: const Text(
                        '暂无自定义贴纸，长按图片消息选「存为表情」即可添加',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      10,
                      12,
                      12 + widget.bottomInset,
                    ),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 5,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                    itemCount: _stickers.length,
                    itemBuilder: (_, index) {
                      final s = _stickers[index];
                      final bytes = _stickerBytes[s.stickerId];
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: bytes == null
                            ? null
                            : () => widget.onSendStickerBytes?.call(bytes),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: line),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: bytes != null
                              ? Image.memory(bytes, fit: BoxFit.contain)
                              : const Center(
                                  child: Icon(
                                    Icons.emoji_emotions_outlined,
                                    size: 20,
                                    color: muted,
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({required this.source, required this.onPick});
  final ImageSource source;
  final ValueChanged<ImageSource> onPick;

  @override
  Widget build(BuildContext context) {
    final gallery = source == ImageSource.gallery;
    return _ComposerOptionTile(
      tileKey: Key(gallery ? 'send-image' : 'take-photo'),
      icon: gallery ? Icons.image_outlined : Icons.photo_camera_outlined,
      tint: gallery ? const Color(0xFF2563EB) : const Color(0xFF1F2937),
      label: gallery ? '相册' : '拍摄',
      onTap: () => onPick(source),
    );
  }
}

double composerOptionsTrayHeight({
  required bool supportsCamera,
  required bool hasVideo,
  required bool hasFile,
  required bool hasMention,
  required bool hasCall,
}) => _AttachmentPanel.fixedHeight(
  supportsCamera: supportsCamera,
  hasVideo: hasVideo,
  hasFile: hasFile,
  hasMention: hasMention,
  hasCall: hasCall,
);

enum StagedMediaKind { photo, video, file }

class StagedMediaItem {
  const StagedMediaItem({
    required this.id,
    required this.kind,
    required this.displayName,
    required this.rawFile,
    required this.rawByteCount,
    this.standardFile,
    this.ownsStandardFile = false,
    this.standardByteCount,
    this.width = 0,
    this.height = 0,
    this.isGif = false,
    this.thumbnailBytes,
    this.isPreparing = false,
    this.isSending = false,
  });

  final String id;
  final StagedMediaKind kind;
  final String displayName;
  final File rawFile;
  final File? standardFile;
  final bool ownsStandardFile;
  final int rawByteCount;
  final int? standardByteCount;
  final int width;
  final int height;
  final bool isGif;
  final Uint8List? thumbnailBytes;
  final bool isPreparing;
  final bool isSending;

  File effectiveFile(bool original) =>
      original ? rawFile : (standardFile ?? rawFile);

  int effectiveByteCount(bool original) =>
      original ? rawByteCount : (standardByteCount ?? rawByteCount);

  StagedMediaItem copyWith({
    File? standardFile,
    bool? ownsStandardFile,
    int? rawByteCount,
    int? standardByteCount,
    int? width,
    int? height,
    bool? isGif,
    Uint8List? thumbnailBytes,
    bool? isPreparing,
    bool? isSending,
  }) {
    return StagedMediaItem(
      id: id,
      kind: kind,
      displayName: displayName,
      rawFile: rawFile,
      rawByteCount: rawByteCount ?? this.rawByteCount,
      standardFile: standardFile ?? this.standardFile,
      ownsStandardFile: ownsStandardFile ?? this.ownsStandardFile,
      standardByteCount: standardByteCount ?? this.standardByteCount,
      width: width ?? this.width,
      height: height ?? this.height,
      isGif: isGif ?? this.isGif,
      thumbnailBytes: thumbnailBytes ?? this.thumbnailBytes,
      isPreparing: isPreparing ?? this.isPreparing,
      isSending: isSending ?? this.isSending,
    );
  }

  Future<void> disposeTempFiles() async {
    if (!ownsStandardFile || standardFile == null) return;
    try {
      if (await standardFile!.exists()) {
        await standardFile!.delete();
      }
    } catch (_) {}
  }
}

String _formatStagedBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).round()} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Fixed-height (116px) staged attachment preview strip aligned 1-to-1 with iOS:
/// 28px header (count/original status + ○ 原图 / ● 原图 capsule toggle with
/// fixed 15x15 icon/spinner slot) + 6px gap + 82px horizontal thumbnail strip
/// (76x76 rounded cards + floating dark circular × button + live byte pill).
class StagedAttachmentStrip extends StatelessWidget {
  const StagedAttachmentStrip({
    super.key,
    required this.items,
    required this.originalPhotos,
    required this.isSending,
    required this.onToggleOriginal,
    required this.onRemove,
    required this.onPreviewPhoto,
  });

  final List<StagedMediaItem> items;
  final bool originalPhotos;
  final bool isSending;
  final VoidCallback onToggleOriginal;
  final ValueChanged<String> onRemove;
  final ValueChanged<StagedMediaItem> onPreviewPhoto;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final hasPhotos = items.any((item) => item.kind == StagedMediaKind.photo);
    final isAnyPreparing = items.any((item) => item.isPreparing);

    return Container(
      key: const Key('staged-attachment-strip'),
      height: 116,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: Colors.white,
      foregroundDecoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB), width: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      originalPhotos && hasPhotos
                          ? '原图 · 保留原始画质与拍摄信息'
                          : '已选 ${items.length} 项',
                      key: const Key('staged-strip-status'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: muted,
                        height: 1.2,
                      ),
                    ),
                  ),
                  if (hasPhotos) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      key: const Key('staged-original-toggle'),
                      onTap: (isSending || isAnyPreparing)
                          ? null
                          : onToggleOriginal,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        height: 26,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: originalPhotos
                              ? const Color(0x14000000)
                              : const Color(0xFFF2F5F3),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 15,
                              height: 15,
                              child: Center(
                                child: isAnyPreparing
                                    ? const SizedBox(
                                        width: 11,
                                        height: 11,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.6,
                                          color: muted,
                                        ),
                                      )
                                    : Icon(
                                        originalPhotos
                                            ? Icons.check_circle_rounded
                                            : Icons
                                                  .radio_button_unchecked_rounded,
                                        size: 14,
                                        color: originalPhotos ? green : muted,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '原图',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: originalPhotos ? ink : muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 2),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final item = items[index];
                return _StagedAttachmentCard(
                  key: ValueKey('staged-card-${item.id}'),
                  item: item,
                  originalPhotos: originalPhotos,
                  isSending: isSending,
                  onRemove: () => onRemove(item.id),
                  onPreviewPhoto: item.kind == StagedMediaKind.photo &&
                          !item.isPreparing
                      ? () => onPreviewPhoto(item)
                      : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StagedAttachmentCard extends StatelessWidget {
  const _StagedAttachmentCard({
    super.key,
    required this.item,
    required this.originalPhotos,
    required this.isSending,
    required this.onRemove,
    this.onPreviewPhoto,
  });

  final StagedMediaItem item;
  final bool originalPhotos;
  final bool isSending;
  final VoidCallback onRemove;
  final VoidCallback? onPreviewPhoto;

  @override
  Widget build(BuildContext context) {
    final isVisual = item.kind != StagedMediaKind.file;
    return SizedBox(
      width: isVisual ? 82 : 202,
      height: 82,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 6,
            right: 6,
            bottom: 0,
            child: isVisual ? _buildVisualCard() : _buildFileCard(),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              key: ValueKey('staged-remove-${item.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: isSending ? null : onRemove,
              child: SizedBox(
                width: 30,
                height: 30,
                child: Align(
                  alignment: Alignment.topRight,
                  child: Opacity(
                    opacity: isSending ? 0.4 : 1.0,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0xAD000000),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0x47FFFFFF),
                          width: 0.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisualCard() {
    final badgeText = item.isPreparing
        ? null
        : item.kind == StagedMediaKind.video
        ? '视频 · ${_formatStagedBytes(item.rawByteCount)}'
        : item.isGif
        ? 'GIF'
        : _formatStagedBytes(item.effectiveByteCount(originalPhotos));

    Widget content;
    if (item.isPreparing) {
      content = const ColoredBox(
        color: Color(0xFFF2F5F3),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: muted),
          ),
        ),
      );
    } else if (item.kind == StagedMediaKind.video) {
      content = ColoredBox(
        color: const Color(0xFF1F2937),
        child: Center(
          child: Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: Color(0x7A000000),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.play_arrow_rounded,
              size: 18,
              color: Colors.white,
            ),
          ),
        ),
      );
    } else if (item.thumbnailBytes != null) {
      content = Image.memory(
        item.thumbnailBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        width: 76,
        height: 76,
      );
    } else {
      content = Image.file(
        item.rawFile,
        fit: BoxFit.cover,
        cacheWidth: 240,
        gaplessPlayback: true,
        width: 76,
        height: 76,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: Color(0xFFF2F5F3),
          child: Center(
            child: Icon(Icons.image_outlined, size: 22, color: muted),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onPreviewPhoto,
      child: Container(
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x1A000000), width: 0.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            content,
            if (badgeText != null)
              Positioned(
                left: 5,
                bottom: 5,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x8F000000),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            if (item.isSending)
              const ColoredBox(
                color: Color(0x6B000000),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileCard() {
    return Container(
      width: 196,
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x1F000000), width: 0.5),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF2F5F3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: item.isSending
                ? const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: green,
                      ),
                    ),
                  )
                : const Icon(
                    Icons.insert_drive_file_rounded,
                    size: 20,
                    color: Color(0xFFA86B18),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.isSending
                      ? '正在上传'
                      : _formatStagedBytes(item.rawByteCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StagedPhotoPreviewDialog extends StatelessWidget {
  const StagedPhotoPreviewDialog({
    super.key,
    required this.item,
    required this.originalPhotos,
  });

  final StagedMediaItem item;
  final bool originalPhotos;

  @override
  Widget build(BuildContext context) {
    final file = item.effectiveFile(originalPhotos);
    final sizeLabel = _formatStagedBytes(
      item.effectiveByteCount(originalPhotos),
    );
    return Scaffold(
      key: const Key('staged-photo-preview'),
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: const CloseButton(),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            Text(
              '${originalPhotos ? '原图' : '标准画质'} · $sizeLabel',
              style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF)),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Image.file(
              file,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded || frame != null) return child;
                if (item.thumbnailBytes != null) {
                  return Image.memory(
                    item.thumbnailBytes!,
                    fit: BoxFit.contain,
                  );
                }
                return const CircularProgressIndicator(color: Colors.white);
              },
            ),
          ),
        ),
      ),
    );
  }
}

Future<bool> _composePhoto(
  BuildContext context,
  WidgetRef ref, {
  int? conversationId,
  ImageSource source = ImageSource.gallery,
}) async {
  final library = ref.read(photoLibraryProvider);
  if (library.busy) return false;
  library.busy = true;
  try {
    final draft = conversationId == null
        ? await library.recover()
        : await library.pick(conversationId, source: source);
    if (draft == null || !context.mounted) return false;
    final id = draft.conversationId;
    if (!ref.read(engineProvider).hasContact(id) ||
        ref.read(contactDeletedProvider(id))) {
      return false;
    }
    final recipient = ref.read(contactDisplayNameProvider(id));
    final confirmed = await Navigator.of(context, rootNavigator: true)
        .push<bool>(
          MaterialPageRoute(
            builder: (_) =>
                _PhotoConfirmation(file: draft.file, recipient: recipient),
          ),
        );
    if (confirmed != true ||
        !context.mounted ||
        ref.read(contactDeletedProvider(id))) {
      return false;
    }
    final image = await library.save(draft);
    if (context.mounted &&
        ref.read(messageActionsProvider).sendImage(id, image)) {
      return true;
    }
    await library.fileFor(image.localFileName!).delete();
  } catch (error) {
    if (context.mounted) {
      final message = switch (error) {
        PlatformException(code: 'camera_access_denied') => '请在系统设置中允许涟漪使用相机。',
        PlatformException(code: 'camera_access_restricted') =>
          '此设备已限制相机使用，可从相册选择图片。',
        PlatformException(code: 'no_available_camera') => '未找到可用相机，可从相册选择图片。',
        _ => '图片处理失败，请重试。',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  } finally {
    library.busy = false;
  }
  return false;
}

class _PhotoConfirmation extends StatelessWidget {
  const _PhotoConfirmation({required this.file, required this.recipient});
  final File file;
  final String recipient;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('photo-confirmation'),
      backgroundColor: const Color(0xFF16221E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: CloseButton(key: const Key('close-image-preview')),
        title: Text(
          '发送给$recipient',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.devicePixelRatioOf(context);
            return Image(
              image: ResizeImage(
                FileImage(file),
                width: (constraints.maxWidth * scale * 2).ceil(),
                height: (constraints.maxHeight * scale * 2).ceil(),
                policy: ResizeImagePolicy.fit,
              ),
              fit: BoxFit.contain,
              semanticLabel: '照片预览',
              errorBuilder: (_, _, _) => const Center(
                child: Text('无法读取这张图片', style: TextStyle(color: Colors.white)),
              ),
              frameBuilder: (context, child, frame, _) => Column(
                children: [
                  Expanded(
                    child: Center(child: InteractiveViewer(child: child)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('confirm-send-photo'),
                        onPressed: frame == null
                            ? null
                            : () {
                                if (ModalRoute.of(context)?.isCurrent == true) {
                                  Navigator.of(context).pop(true);
                                }
                              },
                        child: const Text('发送'),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
