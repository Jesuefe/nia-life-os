import 'package:flutter/material.dart';

import '../services/commands.dart';
import '../theme.dart';

class _Msg {
  final String text;
  final bool fromNia;
  _Msg(this.text, this.fromNia);
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <_Msg>[
    _Msg('Hi, I\'m Nia. I can set timers and alarms on your phone, read your notifications and pop up over any app. Try one below.', true),
  ];
  bool _busy = false;

  static const _suggestions = [
    'Set a timer for 5 minutes',
    'Wake me at 6:30 am',
    'Popup Drink some water 💧',
    'Show the bubble',
    'Summarise my notifications',
  ];

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || _busy) return;
    setState(() {
      _msgs.add(_Msg(text.trim(), false));
      _busy = true;
    });
    _input.clear();
    final reply = await Commands.handle(text);
    if (!mounted) return;
    setState(() {
      _msgs.add(_Msg(reply, true));
      _busy = false;
    });
    await Future.delayed(const Duration(milliseconds: 50));
    if (_scroll.hasClients) {
      _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppBar(title: const Text('Nia')),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[i];
              return Align(
                alignment: m.fromNia ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                  decoration: BoxDecoration(
                    color: m.fromNia ? Colors.white : NiaColors.ink,
                    borderRadius: BorderRadius.circular(18),
                    border: m.fromNia ? Border.all(color: NiaColors.sand) : null,
                  ),
                  child: Text(m.text, style: TextStyle(color: m.fromNia ? NiaColors.ink : NiaColors.cream, fontSize: 15)),
                ),
              );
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
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: 'Ask Nia…',
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: NiaColors.sand)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: NiaColors.sand)),
                  ),
                ),
              ),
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
