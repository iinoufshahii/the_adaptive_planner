import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../utils/journal_reflection.dart';

/// Gives feedback on journal entries: a mood, a short reply and three steps.
///
/// Uses an AI model through OpenRouter when the app was built with a key.
/// Without one, or when the AI can't be reached, the feedback is made on the
/// device, so an entry never ends up without steps.
class AiService {
  static const _url = 'https://openrouter.ai/api/v1/chat/completions';
  static const _modelId = 'openai/gpt-3.5-turbo';
  static const _temperature = 0.7;
  static const _timeout = Duration(seconds: 20);
  static const _maxSteps = 3;

  static const _systemPrompt =
      'You are an empathetic AI journaling assistant. Your goal is to help the user reflect and feel understood. '
      'Respond ONLY with a valid JSON object with three keys: "mood", "feedback", and "actionableSteps". '
      'The "mood" must be a single string: "Positive", "Negative", "Neutral", or "Mixed". '
      'The "feedback" must be a 2-3 sentence supportive paragraph. '
      'The "actionableSteps" must be an array of exactly 3 short, actionable suggestions as strings.';

  final String _apiKey;
  final http.Client _client;

  AiService({
    String apiKey = const String.fromEnvironment('OPENROUTER_API_KEY'),
    http.Client? client,
  })  : _apiKey = apiKey,
        _client = client ?? http.Client();

  /// Returns a map with the keys 'mood', 'feedback' and 'actionableSteps'.
  Future<Map<String, dynamic>> analyzeJournalEntry(String text) async {
    // Without a key the request can only fail, so the journal text is not
    // sent to the AI provider.
    if (!isApiKeyConfigured()) return reflectOnJournal(text);
    try {
      return await _askAi(text);
    } catch (e) {
      debugPrint('AI analysis failed, using on-device feedback: $e');
      return reflectOnJournal(text);
    }
  }

  /// Throws if the request fails or the answer has no usable steps.
  Future<Map<String, dynamic>> _askAi(String text) async {
    final response = await _client
        .post(
          Uri.parse(_url),
          headers: {
            'Authorization': 'Bearer $_apiKey',
            'Content-Type': 'application/json',
            'HTTP-Referer': 'https://localhost',
            'X-Title': 'Adaptive Planner',
          },
          body: jsonEncode({
            'model': _modelId,
            'messages': [
              {'role': 'system', 'content': _systemPrompt},
              {'role': 'user', 'content': text},
            ],
            'temperature': _temperature,
          }),
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception('status ${response.statusCode}');
    }

    final body = jsonDecode(utf8.decode(response.bodyBytes));
    final content = body['choices'][0]['message']['content'] as String;
    // Models sometimes wrap the JSON in a code block or a sentence.
    final start = content.indexOf('{'), end = content.lastIndexOf('}');
    if (start < 0 || end < start) throw const FormatException('no JSON');
    final answer = jsonDecode(content.substring(start, end + 1));

    final steps = List<String>.from(answer['actionableSteps'] as List)
        .where((step) => step.trim().isNotEmpty)
        .take(_maxSteps)
        .toList();
    if (steps.isEmpty) throw const FormatException('no steps');
    return {
      'mood': answer['mood'] as String? ?? 'Neutral',
      'feedback': answer['feedback'] as String? ?? 'Thank you for sharing.',
      'actionableSteps': steps,
    };
  }

  /// Whether the app was built with an API key.
  bool isApiKeyConfigured() =>
      _apiKey != 'INSERT API KEY' && _apiKey.isNotEmpty;
}
