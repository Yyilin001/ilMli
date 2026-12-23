import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import 'ios_aligned_theme.dart';

/// Unified real-avatar widget backed by `avatarFileCacheProvider` +
/// `ImProfileService` (auto-prefetches missing user avatars with deduplication).
class UserAvatar extends ConsumerWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.userId,
    this.slotId,
    this.isGroup = false,
    this.radius = 20,
    this.loading = false,
  });

  final String name;
  final String? userId;
  final int? slotId;
  final bool isGroup;
  final double radius;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (loading) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: kImGreen.withValues(alpha: 0.14),
        foregroundColor: kImGreen,
        child: const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: kImGreen),
        ),
      );
    }
    ref.watch(liveDirectoryRevisionProvider);
    final avatarFiles = ref.watch(avatarFileCacheProvider);
    final groupAvatarFiles = ref.watch(groupAvatarFileCacheProvider);
    final targetSlotId = slotId;
    if (isGroup && targetSlotId != null) {
      final roomId = ref
          .read(liveRuntimeProvider.notifier)
          .roomIdForSlot(targetSlotId);
      final groupFile = roomId != null
          ? groupAvatarFiles[roomId.rawValue.toUpperCase()]
          : null;
      if (groupFile != null) {
        return ClipOval(
          child: Image.file(
            groupFile,
            width: radius * 2,
            height: radius * 2,
            fit: BoxFit.cover,
            gaplessPlayback: true,
          ),
        );
      }
    }
    final resolvedUserId =
        (userId != null && userId!.trim().isNotEmpty)
            ? userId!.trim().toUpperCase()
            : (!isGroup && slotId != null
                ? ref
                      .read(liveRuntimeProvider.notifier)
                      .peerUserIdForSlot(slotId!)
                : null);
    final file = resolvedUserId != null ? avatarFiles[resolvedUserId] : null;
    if (file != null) {
      return ClipOval(
        child: Image.file(
          file,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    if (resolvedUserId != null && !isGroup) {
      Future.microtask(() {
        try {
          unawaited(
            ref.read(liveRuntimeProvider.notifier).prefetchUserProfiles([
              UserId(resolvedUserId),
            ]),
          );
        } catch (_) {
          // Ignore non-UUID offline/test IDs.
        }
      });
    }
    if (isGroup) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: kImGreen.withValues(alpha: 0.14),
        foregroundColor: kImGreen,
        child: Icon(Icons.groups_rounded, size: radius),
      );
    }
    const palette = <Color>[
      Color(0xFF147D64),
      Color(0xFF2B6CB0),
      Color(0xFF5A67D8),
      Color(0xFFD69E2E),
      Color(0xFFDD6B20),
      Color(0xFF319795),
    ];
    final trimmed = name.trim();
    final initial =
        trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : '?';
    final seed = ((slotId ?? 0).abs() + name.hashCode.abs()) % palette.length;
    return CircleAvatar(
      radius: radius,
      backgroundColor: palette[seed],
      foregroundColor: Colors.white,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Encodes a picked source image into bounded 256px and 128px square JPEGs
/// suitable for user/group avatar upload.
({Uint8List jpeg256, Uint8List jpeg128}) encodeAvatarJpegs(
  Uint8List sourceBytes,
) {
  final decoded = img.decodeImage(sourceBytes);
  if (decoded == null) {
    throw StateError('无法解析所选图片，请换一张重试');
  }
  final oriented = img.bakeOrientation(decoded);
  final sq256 = img.copyResizeCropSquare(
    oriented,
    size: 256,
    interpolation: img.Interpolation.average,
  );
  final sq128 = img.copyResize(
    sq256,
    width: 128,
    height: 128,
    interpolation: img.Interpolation.average,
  );
  var q256 = 86;
  var jpeg256 = Uint8List.fromList(img.encodeJpg(sq256, quality: q256));
  while (jpeg256.length > 256 * 1024 && q256 > 40) {
    q256 -= 10;
    jpeg256 = Uint8List.fromList(img.encodeJpg(sq256, quality: q256));
  }
  var q128 = 84;
  var jpeg128 = Uint8List.fromList(img.encodeJpg(sq128, quality: q128));
  while (jpeg128.length > 64 * 1024 && q128 > 40) {
    q128 -= 10;
    jpeg128 = Uint8List.fromList(img.encodeJpg(sq128, quality: q128));
  }
  return (jpeg256: jpeg256, jpeg128: jpeg128);
}
