import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'settings.dart';

class AiMessage {
  final String role; // 'user' | 'assistant'
  final String content;
  AiMessage(this.role, this.content);
  Map<String, String> toJson() => {'role': role, 'content': content};
}

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

/// Sends a conversation to the chosen AI provider and returns the reply text.
class Ai {
  static const _timeout = Duration(seconds: 45);

  static Future<String> complete(String system, List<AiMessage> messages, {int maxTokens = 900}) async {
    switch (NiaSettings.provider) {
      case AiProvider.groq:
        return _groq(system, messages, maxTokens);
      case AiProvider.gemini:
        return _gemini(system, messages, maxTokens);
      case AiProvider.claude:
        return _claude(system, messages, maxTokens);
      case AiProvider.niaCloud:
        try {
          return await _cloud(system, messages, maxTokens);
        } catch (e) {
          if (kBuiltInGroqKey.isNotEmpty) return _groq(system, messages, maxTokens);
          rethrow;
        }
    }
  }

  static Future<String> _cloud(String system, List<AiMessage> messages, int maxTokens) async {
    final res = await http
        .post(Uri.parse(NiaSettings.cloudUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'system': system,
              'max_tokens': maxTokens,
              'messages': messages.map((m) => m.toJson()).toList(),
            }))
        .timeout(_timeout);
    if (res.statusCode >= 300) throw AiException('Nia cloud returned ${res.statusCode}');
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final text = ((j['content'] as List<dynamic>?)?.firstOrNull as Map<String, dynamic>?)?['text'] as String? ?? '';
    if (text.isEmpty || text.startsWith("I'm a little overwhelmed") || text.startsWith('I had a momentary issue')) {
      throw AiException('Nia cloud is not answering. Add your own Groq or Gemini key in Setup.');
    }
    return text;
  }

  static Future<String> _groq(String system, List<AiMessage> messages, int maxTokens) async {
    final key = NiaSettings.provider == AiProvider.groq && NiaSettings.apiKey.isNotEmpty ? NiaSettings.apiKey : kBuiltInGroqKey;
    if (key.isEmpty) throw AiException('Add your Groq API key in Setup (free at console.groq.com).');
    final res = await http
        .post(Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
            headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $key'},
            body: jsonEncode({
              'model': 'llama-3.3-70b-versatile',
              'max_tokens': maxTokens,
              'temperature': 0.5,
              'response_format': {'type': 'json_object'},
              'messages': [
                {'role': 'system', 'content': system},
                ...messages.map((m) => m.toJson()),
              ],
            }))
        .timeout(_timeout);
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 300) throw AiException('Groq: ${j['error']?['message'] ?? res.statusCode}');
    return (j['choices'] as List<dynamic>)[0]['message']['content'] as String? ?? '';
  }

  static Future<String> _claude(String system, List<AiMessage> messages, int maxTokens) async {
    if (NiaSettings.apiKey.isEmpty) throw AiException('Add your Claude API key in Setup.');
    final res = await http
        .post(Uri.parse('https://api.anthropic.com/v1/messages'),
            headers: {
              'Content-Type': 'application/json',
              'x-api-key': NiaSettings.apiKey,
              'anthropic-version': '2023-06-01',
            },
            body: jsonEncode({
              'model': 'claude-haiku-5-5',
              'max_tokens': maxTokens,
              'system': system,
              'messages': messages.map((m) => m.toJson()).toList(),
            }))
        .timeout(_timeout);
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 300) throw AiException('Claude: ${j['error']?['message'] ?? res.statusCode}');
    return (j['content'] as List<dynamic>).where((b) => b['type'] == 'text').map((b) => b['text']).join();
  }

  static Future<String> _gemini(String system, List<AiMessage> messages, int maxTokens) async {
    if (NiaSettings.apiKey.isEmpty) throw AiException('Add your Gemini API key in Setup.');
    final res = await http
        .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent'),
            headers: {'Content-Type': 'application/json', 'x-goog-api-key': NiaSettings.apiKey},
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': system}
                ]
              },
              'contents': messages
                  .map((m) => {
                        'role': m.role == 'assistant' ? 'model' : 'user',
                        'parts': [
                          {'text': m.content}
                        ],
                      })
                  .toList(),
              'generationConfig': {
                'maxOutputTokens': maxTokens,
                'temperature': 0.5,
                'responseMimeType': 'application/json',
                'thinkingConfig': {'thinkingBudget': 0},
              },
            }))
        .timeout(_timeout);
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 300) throw AiException('Gemini: ${j['error']?['message'] ?? res.statusCode}');
    final parts = (j['candidates'] as List<dynamic>?)?.firstOrNull?['content']?['parts'] as List<dynamic>? ?? [];
    return parts.map((p) => p['text'] ?? '').join();
  }
}
