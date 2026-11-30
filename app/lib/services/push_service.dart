import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'device_bridge.dart';

/// Runs when a push arrives while the app is closed or in the background.
/// Pushes that carry a `notification` block are shown by Android automatically
/// on the high-importance "nia_alerts" channel, so they pop up at the top.
@pragma('vm:entry-point')
Future<void> niaBackgroundPush(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Feature 2 — push notifications (Firebase Cloud Messaging, sent from the VPS).
class PushService {
  static final ValueNotifier<String> status = ValueNotifier('Not started');
  static String? token;

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      status.value = 'Push is off: Firebase is not set up in this build yet';
      return;
    }

    FirebaseMessaging.onBackgroundMessage(niaBackgroundPush);
    final fm = FirebaseMessaging.instance;

    final perm = await fm.requestPermission(alert: true, badge: true, sound: true);
    if (perm.authorizationStatus == AuthorizationStatus.denied) {
      status.value = 'Notifications are blocked. Turn them on in phone settings.';
      return;
    }

    token = await fm.getToken();
    if (token != null) await _register(token!);
    fm.onTokenRefresh.listen(_register);

    // App is open: show the push as a Nia pop-up card over the screen.
    FirebaseMessaging.onMessage.listen((m) async {
      final title = m.notification?.title ?? m.data['title'] ?? 'Nia';
      final body = m.notification?.body ?? m.data['body'] ?? '';
      if (m.data['type'] == 'heads_up') {
        await DeviceBridge.showHeadsUp(title, body);
      } else {
        await DeviceBridge.popup(title, body);
      }
    });
  }

  static Future<void> _register(String t) async {
    token = t;
    try {
      final res = await http.post(
        Uri.parse('$kNiaApi/v1/devices'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'token': t, 'platform': defaultTargetPlatform.name}),
      );
      status.value = res.statusCode < 300
          ? 'Push is on. This phone is registered.'
          : 'Push token received, but the server returned ${res.statusCode}';
    } catch (_) {
      status.value = 'Push token received, but the Nia server could not be reached';
    }
  }
}
