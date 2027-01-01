import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/limits.dart';

/// The one place the app talks to OpenRouter, for the journal and for
/// splitting tasks.
///
/// The key is given with `--dart-define=OPENROUTER_API_KEY=...`. Anyone can
/// read it out of a built app, so use one only for your own testing.
class OpenRouter {
  static const _url = 'https://openrouter.ai/api/v1/chat/completions';
  static const _model = 'openai/gpt-3.5-turbo';

  OpenRouter({
    String apiKey = const String.fromEnvironment('OPENROUTER_API_KEY'),
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
  })  : _apiKey = apiKey,
        _client = client;

  final String _apiKey;
  final http.Client? _client;
  final Duration timeout;

  bool get isConfigured => _apiKey.isNotEmpty && _apiKey != 'INSERT API KEY';

  /// The model's answer to [prompt]. Throws if there is none in time.
  Future<String> ask(
    String prompt, {
    String? instructions,
    double temperature = 0.7,
    int maxTokens = 500,
  }) async {
    final client = _client ?? http.Client();
    try {
      final response = await client
          .post(
            Uri.parse(_url),
            headers: {
              'Authorization': 'Bearer $_apiKey',
              'Content-Type': 'application/json',
              'X-Title': 'Adaptive Planner',
            },
            body: jsonEncode({
              'model': _model,
              'messages': [
                if (instructions != null)
                  {'role': 'system', 'content': instructions},
                {'role': 'user', 'content': shortenForAi(prompt)},
              ],
              'temperature': temperature,
              'max_tokens': maxTokens,
            }),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        throw Exception('status ${response.statusCode}');
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      return body['choices'][0]['message']['content'] as String;
    } finally {
      if (_client == null) client.close();
    }
  }
}

/// Keeps a very long text from making a request slow and expensive.
String shortenForAi(String text) => text.length <= maxAiTextLength
    ? text
    : String.fromCharCodes(text.runes.take(maxAiTextLength));
