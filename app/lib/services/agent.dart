import 'dart:convert';

import 'ai.dart';
import 'device_bridge.dart';
import 'settings.dart';
import 'weather.dart';

/// A chat reply Nia wants to send, waiting for the user's OK.
class PendingReply {
  final String? app;
  final String contact;
  final String text;
  PendingReply(this.app, this.contact, this.text);
}

class AgentResult {
  final String say;
  final List<String> done; // short log of actions taken, shown under the reply
  final PendingReply? pendingReply;
  AgentResult(this.say, {this.done = const [], this.pendingReply});
}

/// Nia's brain: asks the AI what to do, runs phone actions, and loops until it has an answer.
class Agent {
  final List<AiMessage> _history = [];

  static const _maxSteps = 4;

  String _system(Map<String, dynamic> battery) {
    final now = DateTime.now();
    final name = NiaSettings.name.isEmpty ? 'the user' : NiaSettings.name;
    return '''
You are Nia, a warm, sharp personal AI companion living on $name's Android phone. You can answer any question
(general knowledge, advice, writing, maths, planning) AND control the phone with actions.

Context right now:
- Local time: ${now.toIso8601String()} (weekday ${now.weekday}, 1=Monday)
- User: $name${NiaSettings.city.isEmpty ? '' : ', lives in ${NiaSettings.city}'}
- Battery: ${battery['level']}%${battery['charging'] == true ? ' (charging)' : ''}, temperature ${battery['temperatureC']}°C
- Replying to chats: ${NiaSettings.allowReplies ? 'allowed' : 'NOT allowed (tell the user to enable it in Setup)'}

ALWAYS respond with ONE JSON object and nothing else:
{"say": "what you tell the user (short, natural, spoken-friendly)", "actions": [ ... ]}

Available actions (use exact type names; omit "actions" or use [] when none):
- {"type":"set_timer","seconds":300,"label":"Rice"}
- {"type":"set_alarm","hour":6,"minute":30,"label":"Gym"}           (24h clock)
- {"type":"open_app","name":"WhatsApp"}
- {"type":"open_url","url":"https://..."}
- {"type":"get_weather","city":"optional, leave empty for user's location"}
- {"type":"read_notifications","app":"optional app name filter","limit":15}
- {"type":"list_chats"}                       (chats Nia can reply to right now)
- {"type":"reply_message","app":"WhatsApp","contact":"John","text":"On my way!"}
- {"type":"popup","title":"...","body":"..."}  (card over the screen)
- {"type":"bubble","on":true}
- {"type":"list_apps"}
- {"type":"call","who":"Mom"}                               (name from contacts, or a number)
- {"type":"send_whatsapp","contact":"Mom","text":"I'll be home at 7"}   (opens her chat, types it, taps Send)
- {"type":"send_sms","contact":"Mom","text":"..."}
- {"type":"find_contact","query":"John"}                    (returns names + numbers)
- {"type":"phone_action","action":"back|home|recents|notifications|quick_settings|lock|screenshot"}
- {"type":"tap","text":"label of the button/item on screen"}
- {"type":"type_text","text":"..."}                         (into the focused field)
- {"type":"read_screen"}                                    (visible text on screen)

Rules:
- Actions that FETCH data (get_weather, read_notifications, list_chats, list_apps) return results to you in the
  next message as "TOOL_RESULTS". When you fetch, keep "say" empty; answer after you see the results.
- To message someone who has NOT just written to you, use send_whatsapp / send_sms (by contact name).
  reply_message is only for chats from list_chats. "Text/message X" with no app named = send_whatsapp.
- To steer other apps: open_app, then read_screen to see it, then tap / type_text, step by step.
- For reply_message, the contact must match a chat from list_chats. If unsure who, call list_chats first.
  Write the reply in the user's voice, not as Nia. Never reply unless the user asked you to.
- Summarise notifications/messages briefly: who, what, anything urgent.
- Be concise. No markdown. Never invent battery, weather, or messages: fetch them.
''';
  }

  Future<AgentResult> send(String userText) async {
    final battery = await Phone.battery().catchError((_) => <String, dynamic>{});
    _history.add(AiMessage('user', userText));
    if (_history.length > 24) _history.removeRange(0, _history.length - 24);

    final working = List<AiMessage>.from(_history);
    final done = <String>[];
    PendingReply? pending;

    for (var step = 0; step < _maxSteps; step++) {
      final raw = await Ai.complete(_system(battery), working);
      final parsed = _parse(raw);
      final say = (parsed['say'] ?? '').toString().trim();
      final actions = (parsed['actions'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>().toList();

      final results = <Map<String, dynamic>>[];
      for (final a in actions) {
        final r = await _run(a, done);
        if (r is PendingReply) {
          pending = r;
        } else if (r != null) {
          results.add({'action': a['type'], 'result': r});
        }
      }

      if (results.isEmpty || step == _maxSteps - 1) {
        final finalSay = say.isNotEmpty ? say : (done.isNotEmpty ? 'Done.' : 'Okay.');
        _history.add(AiMessage('assistant', jsonEncode({'say': finalSay})));
        return AgentResult(finalSay, done: done, pendingReply: pending);
      }
      working.add(AiMessage('assistant', raw));
      working.add(AiMessage('user', 'TOOL_RESULTS: ${jsonEncode(results)}'));
    }
    return AgentResult('Okay.', done: done);
  }

  Map<String, dynamic> _parse(String raw) {
    var s = raw.trim();
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start >= 0 && end > start) s = s.substring(start, end + 1);
    try {
      final j = jsonDecode(s);
      if (j is Map<String, dynamic>) return j;
    } catch (_) {}
    return {'say': raw.trim()}; // model replied in plain text
  }

  /// Returns: data for the model (Map/List), a PendingReply, or null for fire-and-forget actions.
  Future<Object?> _run(Map<String, dynamic> a, List<String> done) async {
    try {
      switch (a['type']) {
        case 'set_timer':
          final secs = (a['seconds'] as num?)?.toInt() ?? 60;
          final ok = await DeviceBridge.setTimer(Duration(seconds: secs), label: a['label']?.toString());
          done.add(ok ? '⏱ Timer ${_dur(secs)}' : '⚠️ Timer failed');
          return null;
        case 'set_alarm':
          final h = (a['hour'] as num?)?.toInt() ?? 7;
          final m = (a['minute'] as num?)?.toInt() ?? 0;
          final ok = await DeviceBridge.setAlarm(h, m, label: a['label']?.toString());
          done.add(ok ? '⏰ Alarm $h:${m.toString().padLeft(2, '0')}' : '⚠️ Alarm failed');
          return null;
        case 'open_app':
          final opened = await Phone.openApp(a['name']?.toString() ?? '');
          done.add(opened != null ? '📱 Opened $opened' : '⚠️ App "${a['name']}" not found');
          return opened == null ? {'error': 'app not installed'} : null;
        case 'open_url':
          await Phone.openUrl(a['url']?.toString() ?? '');
          done.add('🔗 Opened link');
          return null;
        case 'get_weather':
          done.add('🌤 Checked weather');
          return await Weather.get(city: a['city']?.toString());
        case 'read_notifications':
          if (!await DeviceBridge.notificationAccessGranted()) {
            return {'error': 'Notification access is off. Tell the user to turn it on in Setup.'};
          }
          final filter = (a['app'] ?? '').toString().toLowerCase();
          final limit = (a['limit'] as num?)?.toInt() ?? 15;
          final items = (await DeviceBridge.recentNotifications())
              .where((n) => filter.isEmpty || n.app.toLowerCase().contains(filter))
              .take(limit.clamp(1, 40))
              .map((n) => {'app': n.app, 'from': n.title, 'text': n.text, 'time': n.time.toIso8601String()})
              .toList();
          done.add('🔔 Read ${items.length} notifications');
          return items;
        case 'list_chats':
          final chats = await Phone.replyableChats();
          return chats.map((c) => {'app': c['app'], 'chat': c['title'], 'last': c['text']}).toList();
        case 'list_apps':
          final apps = await Phone.apps();
          return apps.map((x) => x['name']).toList();
        case 'reply_message':
          if (!NiaSettings.allowReplies) {
            return {'error': 'Replying is disabled. Ask the user to enable "Let Nia reply to chats" in Setup.'};
          }
          final reply = PendingReply(a['app']?.toString(), a['contact']?.toString() ?? '', a['text']?.toString() ?? '');
          if (NiaSettings.autoSendReplies) {
            final sentTo = await Phone.reply(app: reply.app, contact: reply.contact, text: reply.text);
            done.add(sentTo != null ? '💬 Replied to $sentTo' : '⚠️ No open chat with ${reply.contact}');
            return sentTo == null ? {'error': 'no replyable chat matches'} : null;
          }
          return reply;
        case 'call':
          if (!await Control.has(Control.contactsPerm)) await Control.request([Control.contactsPerm, Control.callPerm]);
          final r = await Control.call(a['who']?.toString() ?? '');
          done.add(r['ok'] == true ? '📞 Calling ${r['name']}' : '⚠️ ${r['error']}');
          return r['ok'] == true ? null : r;
        case 'send_whatsapp':
        case 'send_sms':
          if (!NiaSettings.allowReplies) {
            return {'error': 'Sending messages is disabled. Ask the user to enable "Let Nia send messages" in Setup.'};
          }
          if (!await Control.has(Control.contactsPerm)) await Control.request([Control.contactsPerm]);
          final who = a['contact']?.toString() ?? '';
          final text = a['text']?.toString() ?? '';
          final r = a['type'] == 'send_sms'
              ? await Control.sms(who, text)
              : await Control.whatsapp(who, text, autoSend: NiaSettings.autoSendReplies);
          if (r['ok'] == true) {
            done.add(r['autoSend'] == true ? '💬 Sent to ${r['name']}' : '💬 Message ready for ${r['name']}, tap Send');
            return null;
          }
          done.add('⚠️ ${r['error']}');
          return r;
        case 'find_contact':
          if (!await Control.has(Control.contactsPerm)) await Control.request([Control.contactsPerm]);
          return await Control.findContacts(a['query']?.toString() ?? '');
        case 'phone_action':
        case 'tap':
        case 'type_text':
        case 'read_screen':
          if (!await Control.accessibilityEnabled()) {
            return {'error': 'Accessibility for Nia is off. Tell the user to turn on "Control the phone" in Setup.'};
          }
          if (a['type'] == 'read_screen') return await Control.screenText();
          final ok = a['type'] == 'phone_action'
              ? await Control.globalAction(a['action']?.toString() ?? '')
              : a['type'] == 'tap'
                  ? await Control.tapText(a['text']?.toString() ?? '')
                  : await Control.typeText(a['text']?.toString() ?? '');
          await Future.delayed(const Duration(milliseconds: 700)); // let the screen update
          return {'ok': ok};
        case 'popup':
          await DeviceBridge.popup(a['title']?.toString() ?? 'Nia', a['body']?.toString() ?? '');
          done.add('🪟 Pop-up shown');
          return null;
        case 'bubble':
          if (a['on'] == false) {
            await DeviceBridge.hideBubble();
          } else {
            await DeviceBridge.showBubble();
          }
          return null;
      }
    } catch (e) {
      return {'error': e.toString()};
    }
    return null;
  }

  String _dur(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    return [if (h > 0) '${h}h', if (m > 0) '${m}m', if (sec > 0) '${sec}s'].join(' ');
  }
}
