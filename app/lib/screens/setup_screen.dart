import 'package:flutter/material.dart';

import '../services/device_bridge.dart';
import '../services/push_service.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'onboarding_screen.dart';

/// Setup tab: profile, AI brain, permissions, replies, and feature tests.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  late final _name = TextEditingController(text: NiaSettings.name);
  late final _city = TextEditingController(text: NiaSettings.city);

  void _toast(String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Widget _header(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Text(t.toUpperCase(),
            style: const TextStyle(fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: Colors.black45)),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        AppBar(title: const Text('Setup')),
        _header('You'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Your name'),
                onChanged: (v) => NiaSettings.name = v,
              ),
              TextField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'Your city (for weather)'),
                onChanged: (v) => NiaSettings.city = v,
              ),
            ]),
          ),
        ),
        _header('Nia\'s brain'),
        const Card(
          margin: EdgeInsets.symmetric(horizontal: 16),
          child: Padding(padding: EdgeInsets.all(16), child: AiProviderPicker()),
        ),
        _header('Phone access'),
        const PermissionList(),
        _header('Messages'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            SwitchListTile(
              title: const Text('Let Nia send messages for me'),
              subtitle: const Text('WhatsApp and SMS, including replies to chats'),
              value: NiaSettings.allowReplies,
              onChanged: (v) => setState(() {
                NiaSettings.allowReplies = v;
                if (!v) NiaSettings.autoSendReplies = false;
              }),
            ),
            SwitchListTile(
              title: const Text('Send without asking me'),
              subtitle: const Text('Off: Nia types the message and you tap Send'),
              value: NiaSettings.autoSendReplies,
              onChanged: NiaSettings.allowReplies ? (v) => setState(() => NiaSettings.autoSendReplies = v) : null,
            ),
            SwitchListTile(
              title: const Text('Speak replies out loud'),
              value: NiaSettings.voiceReplies,
              onChanged: (v) => setState(() => NiaSettings.voiceReplies = v),
            ),
          ]),
        ),
        _header('Push notifications'),
        ValueListenableBuilder<String>(
          valueListenable: PushService.status,
          builder: (_, s, __) => Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: ListTile(
              leading: Icon(s.startsWith('Push is on') ? Icons.check_circle : Icons.info_outline,
                  color: s.startsWith('Push is on') ? NiaColors.moss : NiaColors.accent),
              title: Text(s),
              trailing: TextButton(
                onPressed: () => DeviceBridge.showHeadsUp('Nia', 'This is how Nia\'s alerts look.'),
                child: const Text('Test'),
              ),
            ),
          ),
        ),
        _header('Try it'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(
              onPressed: () async {
                final ok = await DeviceBridge.setTimer(const Duration(minutes: 1), label: 'Nia test');
                _toast(ok ? '1-minute timer set' : 'No Clock app accepted the timer');
              },
              child: const Text('1-min timer'),
            ),
            OutlinedButton(
              onPressed: () async {
                _toast('Go to your home screen — pop-up in 3 seconds');
                await Future.delayed(const Duration(seconds: 3));
                await DeviceBridge.popup('Hello', 'Nia can reach you on top of any app.');
              },
              child: const Text('Pop-up'),
            ),
            OutlinedButton(
              onPressed: () async {
                final b = await Phone.battery();
                _toast('Battery ${b['level']}%${b['charging'] == true ? ', charging' : ''}');
              },
              child: const Text('Battery'),
            ),
          ]),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

/// Live permission checklist (used in onboarding and Setup).
class PermissionList extends StatefulWidget {
  const PermissionList({super.key});

  @override
  State<PermissionList> createState() => _PermissionListState();
}

class _PermissionListState extends State<PermissionList> with WidgetsBindingObserver {
  bool _notif = false, _overlay = false, _location = false, _bubble = false;
  bool _contacts = false, _access = false, _mic = false, _voice = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final n = await DeviceBridge.notificationAccessGranted();
    final o = await DeviceBridge.overlayGranted();
    final l = await Phone.locationGranted();
    final b = await DeviceBridge.bubbleVisible();
    final c = await Control.has(Control.contactsPerm) && await Control.has(Control.callPerm);
    final a = await Control.accessibilityEnabled();
    final m = await Control.has(Control.micPerm);
    final v = await Control.voiceRunning();
    if (mounted) {
      setState(() {
        _notif = n; _overlay = o; _location = l; _bubble = b;
        _contacts = c; _access = a; _mic = m; _voice = v;
      });
    }
  }

  Widget _row(IconData icon, String title, String sub, bool ok, VoidCallback onAllow, {bool restricted = false}) => ListTile(
        leading: Icon(icon, color: NiaColors.ink),
        title: Text(title),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(sub),
          if (restricted && !ok)
            GestureDetector(
              onTap: () => showRestrictedSettingsHelp(context),
              child: const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Says "Restricted setting"? Tap here',
                    style: TextStyle(color: NiaColors.accent, decoration: TextDecoration.underline)),
              ),
            ),
        ]),
        isThreeLine: restricted && !ok,
        trailing: ok
            ? const Icon(Icons.check_circle, color: NiaColors.moss)
            : FilledButton(
                style: FilledButton.styleFrom(backgroundColor: NiaColors.accent), onPressed: onAllow, child: const Text('Allow')),
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        _row(Icons.notifications_active_outlined, 'Read notifications', 'See and reply to WhatsApp, emails, alerts', _notif,
            DeviceBridge.openNotificationAccessSettings,
            restricted: true),
        _row(Icons.layers_outlined, 'Pop up over apps', 'Pop-up cards and the floating bubble', _overlay,
            DeviceBridge.openOverlaySettings,
            restricted: true),
        _row(Icons.call_outlined, 'Contacts & calls', '"Nia, call Mom", "message John"', _contacts, () async {
          await Control.request([Control.contactsPerm, Control.callPerm]);
          _refresh();
        }),
        _row(Icons.touch_app_outlined, 'Control the phone', 'Lets Nia tap Send, press Back/Home, read the screen', _access,
            Control.openAccessibilitySettings,
            restricted: true),
        _row(Icons.location_on_outlined, 'Location', 'Weather where you are', _location, () async {
          await Phone.requestLocation();
          _refresh();
        }),
        SwitchListTile(
          secondary: const Icon(Icons.record_voice_over_outlined, color: NiaColors.ink),
          title: const Text('Hands-free: say "Nia…"'),
          subtitle: const Text('Keeps listening in the background. Uses more battery.'),
          value: _voice,
          onChanged: (v) async {
            if (v) {
              if (!_mic) await Control.request([Control.micPerm]);
              await Control.startVoice();
            } else {
              await Control.stopVoice();
            }
            await Future.delayed(const Duration(milliseconds: 400));
            _refresh();
          },
        ),
        if (_overlay)
          SwitchListTile(
            secondary: const Icon(Icons.bubble_chart_outlined, color: NiaColors.ink),
            title: const Text('Floating Nia bubble'),
            value: _bubble,
            onChanged: (v) async {
              if (v) {
                await DeviceBridge.showBubble();
              } else {
                await DeviceBridge.hideBubble();
              }
              await Future.delayed(const Duration(milliseconds: 300));
              _refresh();
            },
          ),
      ]),
    );
  }
}
