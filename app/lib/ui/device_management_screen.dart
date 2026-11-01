// Task 1.14 skeleton — device management screen (UI Draft, human-finalize later)
import 'package:flutter/material.dart';

typedef DevicesLoader = Future<List<DeviceView>> Function();
typedef DeviceDeleteAction = Future<void> Function(DeviceView device);

class DeviceView {
  const DeviceView({required this.id, required this.displayName, required this.lastSeen});
  final String id;
  final String displayName;
  final String lastSeen;
}

class DeviceManagementScreen extends StatefulWidget {
  const DeviceManagementScreen({super.key, this.loadDevices, this.onDeleteDevice});
  final DevicesLoader? loadDevices;
  final DeviceDeleteAction? onDeleteDevice;

  @override
  State<DeviceManagementScreen> createState() => _DeviceManagementScreenState();
}

class _DeviceManagementScreenState extends State<DeviceManagementScreen> {
  List<DeviceView> _devices = const [];
  bool _loading = true;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final list = await (widget.loadDevices ?? _defaultLoad).call();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _devices = list;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = '無法載入裝置';
      });
    }
  }

  Future<List<DeviceView>> _defaultLoad() async => const [];

  Future<void> _delete(DeviceView dev) async {
    if (widget.onDeleteDevice != null) {
      try {
        await widget.onDeleteDevice!(dev);
        setState(() => _devices = _devices.where((d) => d.id != dev.id).toList());
      } catch (_) {
        setState(() => _message = '登出失敗');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('裝置管理')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_message != null) Text(_message!),
                Expanded(
                  child: ListView.builder(
                    itemCount: _devices.length,
                    itemBuilder: (context, index) {
                      final dev = _devices[index];
                      return ListTile(
                        title: Text(dev.displayName),
                        subtitle: Text(dev.id),
                        trailing: TextButton(
                          onPressed: () => _delete(dev),
                          child: const Text('遠端登出'),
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
