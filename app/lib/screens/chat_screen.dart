import 'package:flutter/material.dart';

import '../services/agent.dart';
import '../services/commands.dart';
import '../services/device_bridge.dart';
import '../services/settings.dart';
import '../theme.dart';

class _Msg {
  final String text;
  final bool fromNia;
  final List<String> done;
  PendingReply? pending;
  bool replySent = false;
  _Msg(this.text, this.fromNia, {this.done = const [], this.pending});
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _agent = Agent();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final List<_Msg> _msgs = [
    _Msg(
      'Hi${NiaSettings.name.isEmpty ? '' : ' ${NiaSettings.name}'}, I\'m Nia. Ask me anything, or tell me to do something on your phone: set timers, check the weather, open apps, read or reply to your messages.',
      true,
    ),
  ];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Control.onVoiceCommand((cmd) => _send(cmd, spoken: true));
    Control.takeVoiceCommand().then((cmd) {
      if (cmd != null && cmd.isNotEmpty) _send(cmd, spoken: true);
    });
  }

  static const _suggestions = [
    'What\'s my battery level?',
    'What\'s the weather today?',
    'Any new WhatsApp messages?',
    'Set a timer for 10 minutes',
    'Call Mom',
    'Send Mom a WhatsApp: I\'ll call you later',
    'Open YouTube',
    'Wake me at 6:30 tomorrow',
  ];

  void _scrollDown() async {
    await Future.delayed(const Duration(milliseconds: 60));
    if (_scroll.hasClients) {
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> _send(String text, {bool spoken = false}) async {
    text = text.trim();
    if (text.isEmpty || _busy) return;
    setState(() {
      _msgs.add(_Msg(text, false));
      _busy = true;
    });
    _input.clear();
    _scrollDown();

    _Msg reply;
    try {
      final r = await _agent.send(text);
      reply = _Msg(r.say, true, done: r.done, pending: r.pendingReply);
    } catch (e) {
      // AI unreachable: fall back to on-device commands so the phone features still work
      final local = await Commands.handle(text);
      reply = _Msg('$local\n\n(${e.toString().replaceFirst('Exception: ', '')})', true);
    }
    if (!mounted) return;
    setState(() {
      _msgs.add(reply);
      _busy = false;
    });
    if (NiaSettings.voiceReplies || spoken) Phone.speak(reply.text);
    _scrollDown();
  }

  Future<void> _listen() async {
    final heard = await Phone.listen();
    if (heard != null && heard.trim().isNotEmpty) _send(heard, spoken: true);
  }

  Future<void> _confirmReply(_Msg m) async {
    final p = m.pending!;
    final sentTo = await Phone.reply(app: p.app, contact: p.contact, text: p.text);
    if (!mounted) return;
    setState(() {
      m.replySent = sentTo != null;
      if (sentTo == null) {
        m.pending = null;
        _msgs.add(_Msg(
            'I couldn\'t find an open ${p.app ?? 'chat'} conversation with ${p.contact}. Nia can only reply to chats that have a recent notification.',
            true));
      }
    });
  }

  Widget _bubble(_Msg m) {
    final maxW = MediaQuery.of(context).size.width * 0.82;
    return Align(
      alignment: m.fromNia ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: maxW),
        decoration: BoxDecoration(
          color: m.fromNia ? Colors.white : NiaColors.ink,
          borderRadius: BorderRadius.circular(18),
          border: m.fromNia ? Border.all(color: NiaColors.sand) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(m.text,
                style: TextStyle(color: m.fromNia ? NiaColors.ink : NiaColors.cream, fontSize: 15, height: 1.35)),
            if (m.done.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: m.done
                    .map((d) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: NiaColors.sand, borderRadius: BorderRadius.circular(10)),
                          child: Text(d, style: const TextStyle(fontSize: 12, color: NiaColors.ink)),
                        ))
                    .toList(),
              ),
            ],
            if (m.pending != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: NiaColors.cream, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Reply to ${m.pending!.contact}${m.pending!.app == null ? '' : ' on ${m.pending!.app}'}:',
                        style: const TextStyle(fontWeight: FontWeight.w600, color: NiaColors.ink)),
                    const SizedBox(height: 4),
                    Text('"${m.pending!.text}"', style: const TextStyle(color: NiaColors.ink)),
                    const SizedBox(height: 8),
                    if (m.replySent)
                      const Text('✓ Sent', style: TextStyle(color: NiaColors.moss, fontWeight: FontWeight.w600))
                    else
                      Row(children: [
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: NiaColors.accent),
                          onPressed: () => _confirmReply(m),
                          child: const Text('Send'),
                        ),
                        const SizedBox(width: 8),
                        TextButton(onPressed: () => setState(() => m.pending = null), child: const Text('Cancel')),
                      ]),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(
          title: const Text('Nia'),
          actions: [
            IconButton(
              tooltip: NiaSettings.voiceReplies ? 'Voice replies on' : 'Voice replies off',
              icon: Icon(NiaSettings.voiceReplies ? Icons.volume_up : Icons.volume_off_outlined),
              onPressed: () {
                setState(() => NiaSettings.voiceReplies = !NiaSettings.voiceReplies);
                if (!NiaSettings.voiceReplies) Phone.stopSpeaking();
              },
            ),
          ],
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: _msgs.length + (_busy ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == _msgs.length) {
                return const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  ),
                );
              }
              return _bubble(_msgs[i]);
            },
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _suggestions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => ActionChip(
              label: Text(_suggestions[i]),
              backgroundColor: NiaColors.sand,
              side: BorderSide.none,
              onPressed: () => _send(_suggestions[i]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Speak to Nia',
                onPressed: _busy ? null : _listen,
                icon: const Icon(Icons.mic_none, color: NiaColors.ink),
              ),
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 4,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: 'Ask Nia…',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: NiaColors.sand)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: NiaColors.sand)),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                onPressed: _busy ? null : () => _send(_input.text),
                style: IconButton.styleFrom(backgroundColor: NiaColors.accent),
                icon: const Icon(Icons.arrow_upward),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
