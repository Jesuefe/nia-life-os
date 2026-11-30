import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

enum AiProvider { niaCloud, groq, gemini, claude }

/// User profile + preferences, stored on the phone.
class NiaSettings {
  static late SharedPreferences _p;

  static Future<void> load() async => _p = await SharedPreferences.getInstance();

  static bool get onboarded => _p.getBool('onboarded') ?? false;
  static set onboarded(bool v) => _p.setBool('onboarded', v);

  static String get name => _p.getString('name') ?? '';
  static set name(String v) => _p.setString('name', v.trim());

  static String get city => _p.getString('city') ?? '';
  static set city(String v) => _p.setString('city', v.trim());

  static AiProvider get provider {
    final i = _p.getInt('provider');
    if (i == null) return kBuiltInGroqKey.isNotEmpty ? AiProvider.groq : AiProvider.niaCloud;
    return AiProvider.values[i.clamp(0, AiProvider.values.length - 1)];
  }
  static set provider(AiProvider v) => _p.setInt('provider', v.index);

  /// API key for the currently selected provider (each provider keeps its own).
  static String get apiKey => _p.getString('apiKey_${provider.name}') ?? '';
  static set apiKey(String v) => _p.setString('apiKey_${provider.name}', v.trim());

  static String get cloudUrl => _p.getString('cloudUrl') ?? 'https://nia-life-os.pages.dev/ai';
  static set cloudUrl(String v) => _p.setString('cloudUrl', v.trim());

  /// Speak Nia's replies out loud.
  static bool get voiceReplies => _p.getBool('voiceReplies') ?? false;
  static set voiceReplies(bool v) => _p.setBool('voiceReplies', v);

  /// Let Nia reply to chats. Each reply is still shown for confirmation unless [autoSendReplies].
  static bool get allowReplies => _p.getBool('allowReplies') ?? false;
  static set allowReplies(bool v) => _p.setBool('allowReplies', v);

  static bool get autoSendReplies => _p.getBool('autoSendReplies') ?? false;
  static set autoSendReplies(bool v) => _p.setBool('autoSendReplies', v);
}
