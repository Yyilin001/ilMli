import 'dart:async';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../shared/ios_aligned_theme.dart';

/// Shows the user's personal QR card (`iim://add-friend?handle=<canonical>`).
Future<void> showPersonalQrCardSheet(
  BuildContext context, {
  required String displayName,
  required String handle,
}) {
  final canonical = PublicHandle.tryParse(handle)?.rawValue ?? 'im_user';
  final uri = ImQrCodePayload.addFriendUri(canonical);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                displayName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: kImInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '@$canonical',
                style: const TextStyle(fontSize: 13, color: kImMuted),
              ),
              const SizedBox(height: 18),
              if (uri != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE5ECE8)),
                  ),
                  child: QrImageView(
                    key: const Key('sheet-personal-qr'),
                    data: uri.toString(),
                    size: 196,
                    backgroundColor: Colors.white,
                  ),
                ),
              const SizedBox(height: 14),
              const Text(
                '扫一扫上方二维码，添加我为好友',
                style: TextStyle(fontSize: 12, color: kImMuted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
