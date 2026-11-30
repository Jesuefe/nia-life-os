import 'dart:async';

import 'package:flutter/material.dart';

import '../services/device_bridge.dart';
import '../theme.dart';

/// Every notification Nia has read from other apps on the phone.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> with WidgetsBindingObserver {
  List<PhoneNotification> _items = [];
  bool _granted = false;
  StreamSubscription<PhoneNotification>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _sub = DeviceBridge.liveNotifications.listen((n) {
      if (mounted) setState(() => _items.insert(0, n));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final granted = await DeviceBridge.notificationAccessGranted();
    final items = await DeviceBridge.recentNotifications();
    if (mounted) setState(() {
      _granted = granted;
      _items = items;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    if (d.inDays < 1) return '${d.inHours}h';
    return '${d.inDays}d';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(
          title: const Text('Inbox'),
          actions: [
            if (_items.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () async {
                  await DeviceBridge.clearNotifications();
                  _load();
                },
              ),
          ],
        ),
        if (!_granted)
          Card(
            margin: const EdgeInsets.all(16),
            child: ListTile(
              leading: const Icon(Icons.lock_open, color: NiaColors.accent),
              title: const Text('Let Nia read your notifications'),
              subtitle: const Text('Turn on Nia under Notification access. Nia will see messages, emails and alerts from your apps.'),
              trailing: FilledButton(onPressed: DeviceBridge.openNotificationAccessSettings, child: const Text('Allow')),
            ),
          ),
        Expanded(
          child: _items.isEmpty
              ? const Center(child: Text('Nothing yet. New notifications will appear here.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final n = _items[i];
                      return Card(
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: NiaColors.sand,
                            child: Text(n.app.isEmpty ? '?' : n.app[0].toUpperCase(), style: const TextStyle(color: NiaColors.ink)),
                          ),
                          title: Text(n.title.isEmpty ? n.app : n.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${n.app} · ${n.text}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: Text(_ago(n.time), style: const TextStyle(color: Colors.black45)),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
