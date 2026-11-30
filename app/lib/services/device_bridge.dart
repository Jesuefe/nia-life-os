import 'dart:convert';

import 'package:flutter/services.dart';

/// A notification Nia read from another app on the phone.
class PhoneNotification {
  final String app;
  final String package;
  final String title;
  final String text;
  final DateTime time;

  PhoneNotification({
    required this.app,
    required this.package,
    required this.title,
    required this.text,
    required this.time,
  });

  factory PhoneNotification.fromJson(Map<String, dynamic> j) => PhoneNotification(
        app: (j['app'] ?? '') as String,
        package: (j['package'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        text: (j['text'] ?? '') as String,
        time: DateTime.fromMillisecondsSinceEpoch((j['time'] ?? 0) as int),
      );
}

/// Talks to the native Android side (MainActivity.kt).
class DeviceBridge {
  static const _ch = MethodChannel('nia/device');
  static const _events = EventChannel('nia/notifications');

  // ---- 1. Notifications from other apps ----
  static Future<bool> notificationAccessGranted() async =>
      await _ch.invokeMethod<bool>('notificationAccessGranted') ?? false;

  static Future<void> openNotificationAccessSettings() =>
      _ch.invokeMethod('openNotificationAccessSettings');

  static Future<List<PhoneNotification>> recentNotifications() async {
    final raw = await _ch.invokeMethod<String>('getRecentNotifications') ?? '[]';
    final list = jsonDecode(raw) as List<dynamic>;
    return list.map((e) => PhoneNotification.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<void> clearNotifications() => _ch.invokeMethod('clearNotifications');

  static Stream<PhoneNotification> get liveNotifications => _events
      .receiveBroadcastStream()
      .map((e) => PhoneNotification.fromJson(jsonDecode(e as String) as Map<String, dynamic>));

  // ---- 1. Clock ----
  static Future<bool> setTimer(Duration d, {String? label, bool skipUi = true}) async =>
      await _ch.invokeMethod<bool>('setTimer', {
        'seconds': d.inSeconds,
        'label': label,
        'skipUi': skipUi,
      }) ??
      false;

  static Future<bool> setAlarm(int hour, int minute, {String? label, List<int> days = const [], bool skipUi = true}) async =>
      await _ch.invokeMethod<bool>('setAlarm', {
        'hour': hour,
        'minute': minute,
        'label': label,
        'days': days,
        'skipUi': skipUi,
      }) ??
      false;

  static Future<void> showAlarms() => _ch.invokeMethod('showAlarms');
  static Future<void> showTimers() => _ch.invokeMethod('showTimers');

  // ---- 3. Pop-ups ----
  static Future<bool> overlayGranted() async => await _ch.invokeMethod<bool>('overlayGranted') ?? false;
  static Future<void> openOverlaySettings() => _ch.invokeMethod('openOverlaySettings');
  static Future<bool> bubbleVisible() async => await _ch.invokeMethod<bool>('bubbleVisible') ?? false;
  static Future<bool> showBubble() async => await _ch.invokeMethod<bool>('showBubble') ?? false;
  static Future<void> hideBubble() => _ch.invokeMethod('hideBubble');

  /// Shows a card over any app. Falls back to a heads-up notification
  /// if "Display over other apps" isn't granted. Returns 'overlay' or 'notification'.
  static Future<String> popup(String title, String body, {int seconds = 6}) async =>
      await _ch.invokeMethod<String>('popup', {'title': title, 'body': body, 'seconds': seconds}) ?? 'notification';

  static Future<void> showHeadsUp(String title, String body) =>
      _ch.invokeMethod('showHeadsUp', {'title': title, 'body': body});
}
