import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Unified Camera + Photo-Library QR scanner aligned with iOS `IMQRCodeSupport`.
///
/// Automatically recognizes `iim://add-friend?handle=...` and 43-char group
/// invite tokens, returning the recognized raw string to the caller.
class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const <BarcodeFormat>[BarcodeFormat.qrCode],
  );
  bool _handled = false;
  String? _hint;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onRawCode(String raw) {
    if (_handled) return;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final parsed = ImQrCodePayload.parse(trimmed);
    if (parsed == null) {
      setState(() => _hint = '未识别为好友名片或群聊邀请码');
      return;
    }
    _handled = true;
    Navigator.of(context).pop<String>(trimmed);
  }

  Future<void> _pickFromGallery() async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      final capture = await _controller.analyzeImage(picked.path);
      final raw = capture?.barcodes.firstOrNull?.rawValue;
      if (raw != null && raw.isNotEmpty) {
        _onRawCode(raw);
      } else if (mounted) {
        setState(() => _hint = '未在所选图片中识别到二维码');
      }
    } catch (e) {
      if (mounted) setState(() => _hint = '识图失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('qr-scanner-page'),
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('扫一扫'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: '闪光灯',
            onPressed: () => unawaited(_controller.toggleTorch()),
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
          TextButton(
            onPressed: _pickFromGallery,
            child: const Text('相册', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              for (final barcode in capture.barcodes) {
                final raw = barcode.rawValue;
                if (raw != null && raw.isNotEmpty) {
                  _onRawCode(raw);
                  return;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF147D64), width: 2.5),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _hint ?? '将好友名片或群聊邀请二维码放入框内',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
