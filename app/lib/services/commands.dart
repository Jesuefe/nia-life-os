import 'device_bridge.dart';

/// Turns plain sentences into phone actions.
/// This is the on-device layer; the AI layer will call the same actions later.
class Commands {
  static final _num = r'(\d+(?:\.\d+)?)';

  static Future<String> handle(String input) async {
    final text = input.toLowerCase().trim();
    if (text.isEmpty) return 'Tell me what to do, e.g. "set a timer for 10 minutes".';

    // --- Timer: "timer 10 min", "set a timer for 1 hour 30 minutes", "remind me in 45 seconds"
    if (text.contains('timer') || RegExp(r'\bin \d').hasMatch(text)) {
      final d = _parseDuration(text);
      if (d != null && d.inSeconds > 0) {
        final label = _labelAfter(text, 'for') ?? 'Nia timer';
        final ok = await DeviceBridge.setTimer(d, label: label);
        return ok
            ? 'Timer set for ${_fmt(d)} in your Clock app.'
            : 'I could not find a Clock app that accepts timers on this phone.';
      }
    }

    // --- Alarm: "alarm at 6:30 am", "wake me up at 7", "set an alarm for 21:15"
    if (text.contains('alarm') || text.contains('wake me')) {
      final t = _parseTime(text);
      if (t != null) {
        final ok = await DeviceBridge.setAlarm(t.$1, t.$2, label: 'Nia');
        final mm = t.$2.toString().padLeft(2, '0');
        return ok ? 'Alarm set for ${t.$1}:$mm.' : 'I could not set the alarm on this phone.';
      }
      if (text.contains('show')) {
        await DeviceBridge.showAlarms();
        return 'Opening your alarms.';
      }
    }

    // --- Pop-ups
    if (text.startsWith('popup') || text.startsWith('pop up') || text.startsWith('pop-up')) {
      final msg = input.replaceFirst(RegExp(r'^(popup|pop up|pop-up)\s*', caseSensitive: false), '');
      final via = await DeviceBridge.popup('Message', msg.isEmpty ? 'Hello from Nia 👋' : msg);
      return via == 'overlay'
          ? 'Pop-up shown over your screen.'
          : 'Shown as a notification. Allow "Display over other apps" for full pop-ups.';
    }
    if (text.contains('bubble')) {
      if (text.contains('off') || text.contains('hide')) {
        await DeviceBridge.hideBubble();
        return 'Bubble hidden.';
      }
      final ok = await DeviceBridge.showBubble();
      return ok ? 'The Nia bubble is now on your screen.' : 'Allow "Display over other apps" first (Setup tab).';
    }

    // --- Notifications summary
    if (text.contains('notification')) {
      final items = await DeviceBridge.recentNotifications();
      if (items.isEmpty) return 'No notifications captured yet. Make sure Notification access is on.';
      final byApp = <String, int>{};
      for (final n in items.take(50)) {
        byApp[n.app] = (byApp[n.app] ?? 0) + 1;
      }
      final top = byApp.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return 'Recent notifications: ${top.take(5).map((e) => '${e.key} (${e.value})').join(', ')}.';
    }

    return 'I can set timers and alarms, show pop-ups, toggle the bubble, and read your notifications. '
        'Try "set a timer for 5 minutes" or "wake me at 6:30".';
  }

  static Duration? _parseDuration(String t) {
    int h = 0, m = 0, s = 0;
    var found = false;
    for (final mt in RegExp('$_num\\s*(hours?|hrs?|h)\\b').allMatches(t)) {
      final v = double.parse(mt.group(1)!);
      h += v.floor();
      m += ((v - v.floor()) * 60).round();
      found = true;
    }
    for (final mt in RegExp('$_num\\s*(minutes?|mins?|m)\\b').allMatches(t)) {
      m += double.parse(mt.group(1)!).round();
      found = true;
    }
    for (final mt in RegExp('$_num\\s*(seconds?|secs?|s)\\b').allMatches(t)) {
      s += double.parse(mt.group(1)!).round();
      found = true;
    }
    if (!found) {
      final bare = RegExp(r'\b(\d+)\b').firstMatch(t);
      if (bare == null) return null;
      m = int.parse(bare.group(1)!); // "timer 10" -> 10 minutes
    }
    return Duration(hours: h, minutes: m, seconds: s);
  }

  /// Returns (hour24, minute).
  static (int, int)? _parseTime(String t) {
    final all = RegExp(r'(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)?').allMatches(t).toList();
    if (all.isEmpty) return null;
    final mt = all.last;
    var hour = int.parse(mt.group(1)!);
    final minute = int.tryParse(mt.group(2) ?? '0') ?? 0;
    final ampm = mt.group(3);
    if (ampm != null && ampm.startsWith('p') && hour < 12) hour += 12;
    if (ampm != null && ampm.startsWith('a') && hour == 12) hour = 0;
    if (hour > 23 || minute > 59) return null;
    return (hour, minute);
  }

  static String? _labelAfter(String t, String word) {
    // "timer for 10 minutes for rice" -> "rice"
    final parts = t.split(' $word ');
    if (parts.length < 3) return null;
    final label = parts.last.trim();
    return label.isEmpty ? null : label[0].toUpperCase() + label.substring(1);
  }

  static String _fmt(Duration d) {
    final out = <String>[];
    if (d.inHours > 0) out.add('${d.inHours} h');
    if (d.inMinutes % 60 > 0) out.add('${d.inMinutes % 60} min');
    if (d.inSeconds % 60 > 0) out.add('${d.inSeconds % 60} s');
    return out.join(' ');
  }
}
