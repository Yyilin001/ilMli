import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/live_runtime.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';
import '../shared/user_avatar.dart';

/// Real server-synced profile display name editor (`PUT /api/profile/me`).
class LiveProfileEditPage extends ConsumerStatefulWidget {
  const LiveProfileEditPage({
    super.key,
    required this.initialDisplayName,
    this.onLocalFallback,
  });

  final String initialDisplayName;
  final VoidCallback? onLocalFallback;

  @override
  ConsumerState<LiveProfileEditPage> createState() =>
      _LiveProfileEditPageState();
}

class _LiveProfileEditPageState extends ConsumerState<LiveProfileEditPage> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initialDisplayName,
  );
  bool _saving = false;
  bool _uploadingAvatar = false;
  String? _status;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar) return;
    final settings = ref.read(imAccountSettingsClientProvider);
    final media = await ref.read(imMediaRemoteServiceProvider.future);
    if (settings == null || media == null) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _uploadingAvatar = true;
      _status = null;
    });
    try {
      final rawBytes = await picked.readAsBytes();
      final encoded = encodeAvatarJpegs(rawBytes);
      final mediaId = await media.uploadUserAvatar(
        bytes: encoded.jpeg256,
        thumbnail128Bytes: encoded.jpeg128,
        contentType: 'image/jpeg',
        displayName: 'avatar.jpg',
        pixelWidth: 256,
        pixelHeight: 256,
      );
      await settings.updateProfile(avatarMediaId: mediaId);
      ref
          .read(liveRuntimeProvider.notifier)
          .applyOwnProfile(avatarMediaId: mediaId.rawValue);
      final myUserId = ref
          .read(imSessionControllerProvider)
          .state
          .session
          ?.identity
          .userId;
      if (myUserId != null) {
        final upper = myUserId.rawValue.toUpperCase();
        final cachedFile = await media.writeAvatarBytesToCache(
          cacheKey: '${upper}_${mediaId.rawValue}',
          bytes: encoded.jpeg256,
        );
        if (mounted) {
          ref.read(avatarFileCacheProvider.notifier).put(upper, cachedFile);
        }
        unawaited(
          ref
              .read(liveRuntimeProvider.notifier)
              .prefetchUserProfiles([myUserId], forceRefresh: true),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('云端头像已更新')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '上传头像失败：$e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    if (_uploadingAvatar) return;
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) return;
    setState(() {
      _uploadingAvatar = true;
      _status = null;
    });
    try {
      await settings.updateProfile(removeAvatar: true);
      ref.read(liveRuntimeProvider.notifier).applyOwnProfile(removeAvatar: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已清除云端头像')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '清除头像失败：$e');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _saving) return;
    final settings = ref.read(imAccountSettingsClientProvider);
    if (settings == null) {
      widget.onLocalFallback?.call();
      return;
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await settings.updateDisplayName(name);
      ref.read(liveRuntimeProvider.notifier).applyOwnProfile(displayName: name);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('云端昵称已更新')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '更新失败：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('live-profile-edit-page'),
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('编辑资料'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: kImGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: _saving ? null : _save,
              child: const Text('保存'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          IosAlignedCard(
            child: Row(
              children: [
                UserAvatar(
                  name: _nameController.text.trim().isNotEmpty
                      ? _nameController.text.trim()
                      : '我',
                  userId: ref
                      .read(imSessionControllerProvider)
                      .state
                      .session
                      ?.identity
                      .userId
                      .rawValue,
                  radius: 28,
                  loading: _uploadingAvatar,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '云端头像',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kImInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _uploadingAvatar ? '正在上传并同步头像…' : '支持从相册选择图片并同步到所有设备',
                        style: const TextStyle(fontSize: 12, color: kImMuted),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('live-profile-upload-avatar'),
                  onPressed: _uploadingAvatar ? null : _pickAndUploadAvatar,
                  child: const Text('更换'),
                ),
                TextButton(
                  key: const Key('live-profile-remove-avatar'),
                  onPressed: _uploadingAvatar ? null : _removeAvatar,
                  child: const Text(
                    '清除',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          IosAlignedCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '公开昵称',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: kImInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('live-profile-name-input'),
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: '输入新昵称',
                    filled: true,
                    fillColor: kImBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (_status != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _status!,
                    style: const TextStyle(fontSize: 12, color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
