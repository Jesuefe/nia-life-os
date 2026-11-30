import 'package:flutter/material.dart';

import '../services/device_bridge.dart';
import '../services/push_service.dart';
import '../theme.dart';

/// One place to grant Nia's phone permissions and test each feature.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> with WidgetsBindingObserver {
  bool _notif = false, _overlay = false, _bubble = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final n = await DeviceBridge.notificationAccessGranted();
    final o = await DeviceBridge.overlayGranted();
    final b = await DeviceBridge.bubbleVisible();
    if (mounted) setState(() { _notif = n; _overlay = o; _bubble = b; });
  }

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Widget _section(String title, String subtitle, bool ok, List<Widget> actions) => Card(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, color: ok ? NiaColors.moss : NiaColors.accent),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              ]),
              const SizedBox(height: 6),
              Text(subtitle, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        AppBar(title: const Text('Setup')),
        _section(
          '1 · Read notifications',
          'Lets Nia see messages, emails and alerts from all your apps.',
          _notif,
          [
            FilledButton(onPressed: DeviceBridge.openNotificationAccessSettings, child: Text(_notif ? 'Manage' : 'Allow')),
          ],
        ),
        _section(
          '1 · Clock: timers and alarms',
          'Nia sets real timers and alarms in your phone\'s Clock app.',
          true,
          [
            OutlinedButton(
              onPressed: () async {
                final ok = await DeviceBridge.setTimer(const Duration(minutes: 1), label: 'Nia test');
                _toast(ok ? '1-minute timer set' : 'No Clock app accepted the timer');
              },
              child: const Text('Test 1-min timer'),
            ),
            OutlinedButton(onPressed: DeviceBridge.showAlarms, child: const Text('Open alarms')),
          ],
        ),
        ValueListenableBuilder<String>(
          valueListenable: PushService.status,
          builder: (_, s, __) => _section(
            '2 · Push notifications',
            s,
            s.startsWith('Push is on'),
            [
              OutlinedButton(
                onPressed: () => DeviceBridge.showHeadsUp('Nia', 'This is how Nia\'s alerts look.'),
                child: const Text('Test alert'),
              ),
              if (PushService.token != null)
                TextButton(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Device push token'),
                      content: SelectableText(PushService.token!),
                    ),
                  ),
                  child: const Text('Show token'),
                ),
            ],
          ),
        ),
        _section(
          '3 · Pop-ups over other apps',
          'Allow "Display over other apps" so Nia can pop up and float a bubble on any screen.',
          _overlay,
          [
            if (!_overlay) FilledButton(onPressed: DeviceBridge.openOverlaySettings, child: const Text('Allow')),
            if (_overlay)
              OutlinedButton(
                onPressed: () async {
                  _toast('Go to your home screen — the pop-up arrives in 3 seconds');
                  await Future.delayed(const Duration(seconds: 3));
                  await DeviceBridge.popup('Hello', 'Nia can reach you on top of any app.');
                },
                child: const Text('Test pop-up'),
              ),
            if (_overlay)
              FilledButton.tonal(
                onPressed: () async {
                  if (_bubble) {
                    await DeviceBridge.hideBubble();
                  } else {
                    await DeviceBridge.showBubble();
                  }
                  await Future.delayed(const Duration(milliseconds: 300));
                  _refresh();
                },
                child: Text(_bubble ? 'Hide bubble' : 'Show bubble'),
              ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
