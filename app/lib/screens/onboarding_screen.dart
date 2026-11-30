import 'package:flutter/material.dart';

import '../config.dart';
import '../services/device_bridge.dart';
import '../services/settings.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'setup_screen.dart';

/// First run: name, city, AI brain, then phone permissions.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  final _name = TextEditingController(text: NiaSettings.name);
  final _city = TextEditingController(text: NiaSettings.city);
  int _index = 0;

  void _next() {
    FocusScope.of(context).unfocus();
    if (_index == 0) {
      NiaSettings.name = _name.text;
      NiaSettings.city = _city.text;
    }
    if (_index < 2) {
      _page.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else {
      NiaSettings.onboarded = true;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    }
  }

  Widget _field(TextEditingController c, String label, {String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pages = [
      // 1. About you
      ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 24),
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: NiaColors.ink,
              shape: BoxShape.circle,
              border: Border.all(color: NiaColors.accent, width: 3),
            ),
            child: const Text('N',
                style: TextStyle(fontFamily: 'serif', fontSize: 36, fontWeight: FontWeight.bold, color: NiaColors.cream)),
          ),
          const SizedBox(height: 24),
          const Text('Meet Nia',
              style: TextStyle(fontFamily: 'serif', fontSize: 34, fontWeight: FontWeight.bold, color: NiaColors.ink)),
          const SizedBox(height: 8),
          const Text('Your companion that lives on your phone. Let\'s get to know each other.',
              style: TextStyle(fontSize: 16, color: Colors.black54)),
          const SizedBox(height: 28),
          _field(_name, 'What should I call you?'),
          _field(_city, 'Which city do you live in?', hint: 'e.g. Kigali'),
        ],
      ),
      // 2. AI brain
      const _AiStep(),
      // 3. Permissions
      ListView(
        children: const [
          Padding(
            padding: EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: Text('Give Nia access',
                style: TextStyle(fontFamily: 'serif', fontSize: 28, fontWeight: FontWeight.bold, color: NiaColors.ink)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text('Turn on what you want Nia to use. You can change this anytime in Setup.',
                style: TextStyle(color: Colors.black54)),
          ),
          PermissionList(),
        ],
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _page,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _index = i),
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  ...List.generate(
                    3,
                    (i) => Container(
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _index ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index ? NiaColors.accent : NiaColors.sand,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: NiaColors.ink, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
                    onPressed: _next,
                    child: Text(_index == 2 ? 'Start' : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiStep extends StatelessWidget {
  const _AiStep();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          Text('Nia\'s brain',
              style: TextStyle(fontFamily: 'serif', fontSize: 28, fontWeight: FontWeight.bold, color: NiaColors.ink)),
          SizedBox(height: 8),
          Text(
              'Groq is free and works out of the box. Switch to Claude anytime by pasting a Claude API key.',
              style: TextStyle(color: Colors.black54)),
          SizedBox(height: 16),
          AiProviderPicker(),
        ],
      );
}

/// Reusable AI provider + key form (used in onboarding and Setup).
class AiProviderPicker extends StatefulWidget {
  const AiProviderPicker({super.key});

  @override
  State<AiProviderPicker> createState() => _AiProviderPickerState();
}

class _AiProviderPickerState extends State<AiProviderPicker> {
  final _key = TextEditingController(text: NiaSettings.apiKey);

  @override
  Widget build(BuildContext context) {
    final p = NiaSettings.provider;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<AiProvider>(
          segments: const [
            ButtonSegment(value: AiProvider.niaCloud, label: Text('Cloud')),
            ButtonSegment(value: AiProvider.groq, label: Text('Groq')),
            ButtonSegment(value: AiProvider.gemini, label: Text('Gemini')),
            ButtonSegment(value: AiProvider.claude, label: Text('Claude')),
          ],
          showSelectedIcon: false,
          selected: {p},
          onSelectionChanged: (s) => setState(() {
            NiaSettings.provider = s.first;
            _key.text = NiaSettings.apiKey;
          }),
        ),
        if (p != AiProvider.niaCloud) ...[
          const SizedBox(height: 14),
          TextField(
            controller: _key,
            obscureText: true,
            onChanged: (v) => NiaSettings.apiKey = v,
            decoration: InputDecoration(
              labelText: switch (p) {
                AiProvider.groq => kBuiltInGroqKey.isEmpty ? 'Groq API key (gsk_…)' : 'Own Groq key (optional — Nia has one built in)',
                AiProvider.claude => 'Claude API key (sk-ant-…)',
                _ => 'Gemini API key (AIza…)',
              },
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 6),
          const Text('Stored only on this phone.', style: TextStyle(fontSize: 12, color: Colors.black45)),
        ],
      ],
    );
  }
}

/// Opens Android's app info page, where "Allow restricted settings" lives.
Future<void> showRestrictedSettingsHelp(BuildContext context) => showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Seeing "Restricted setting"?'),
        content: const Text(
            'Android blocks this for apps installed outside the Play Store.\n\n'
            '1. Tap "Open app info" below\n'
            '2. Tap ⋮ (top right) → "Allow restricted settings"\n'
            '3. Confirm with your PIN\n'
            '4. Come back and tap Allow again'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Phone.openAppSettings();
            },
            child: const Text('Open app info'),
          ),
        ],
      ),
    );
