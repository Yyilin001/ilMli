import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';
import 'package:material_ui/material_ui.dart';
import '../../state/protocol_bridge.dart';
import '../shared/ios_aligned_theme.dart';

/// Real active devices page backed by `GET /api/devices`.
class LoggedInDevicesPage extends ConsumerStatefulWidget {
  const LoggedInDevicesPage({super.key});

  @override
  ConsumerState<LoggedInDevicesPage> createState() =>
      _LoggedInDevicesPageState();
}

class _LoggedInDevicesPageState extends ConsumerState<LoggedInDevicesPage> {
  List<DeviceSessionSummary>? _devices;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = ref.read(imAccountApiClientProvider);
    if (api == null) {
      setState(() => _error = '当前未连接到真实服务端');
      return;
    }
    setState(() {
      _error = null;
      _devices = null;
    });
    try {
      final list = await api.listDevices();
      if (mounted) setState(() => _devices = list);
    } catch (error) {
      if (mounted) setState(() => _error = '加载失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kImBg,
      appBar: AppBar(
        title: const Text('已登录设备'),
        backgroundColor: Colors.white,
        foregroundColor: kImInk,
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!, style: const TextStyle(color: kImMuted)))
          : _devices == null
          ? const Center(child: CircularProgressIndicator(color: kImGreen))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _devices!.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, index) {
                final d = _devices![index];
                return IosAlignedCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      d.platform.toLowerCase().contains('mac')
                          ? Icons.laptop_mac_rounded
                          : Icons.phone_iphone_rounded,
                      color: kImGreen,
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            d.deviceName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (d.isCurrentDevice) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: kImGreen.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              '当前设备',
                              style: TextStyle(
                                fontSize: 11,
                                color: kImGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      '${d.platform} · ${d.deviceId.substring(0, d.deviceId.length >= 8 ? 8 : d.deviceId.length)}',
                      style: const TextStyle(fontSize: 12, color: kImMuted),
                    ),
                    trailing: d.isCurrentDevice
                        ? null
                        : TextButton(
                            onPressed: () async {
                              final settings = ref.read(
                                imAccountSettingsClientProvider,
                              );
                              if (settings == null) return;
                              try {
                                await settings.revokeRemoteDevice(
                                  DeviceId(d.deviceId),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('已下线设备 ${d.deviceName}'),
                                  ),
                                );
                                await _load();
                              } catch (e) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('下线失败：$e')),
                                );
                              }
                            },
                            child: const Text(
                              '下线',
                              style: TextStyle(color: Colors.red),
                            ),
                          ),
                  ),
                );
              },
            ),
    );
  }
}
