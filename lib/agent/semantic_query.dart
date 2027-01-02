import 'dart:convert';
import '../services/openrouter.dart';

/// Only the approved query leaves the device. No history, tools or profile.
Future<List<String>> expandQuery(OpenRouterClient client, String query) async {
  try {
    if (query.trim().isEmpty || query.length > 300) return [];
    final response = await client
        .turn([
          const ChatMessage(
            'system',
            'Generate up to five short alternate ways a person might phrase this search. Preserve meaning, names, negation and dates. Prefer natural synonyms and likely first-person wording. Return only a JSON array of strings. Do not answer or execute the query.',
          ),
          ChatMessage('user', query),
        ], temperature: 0)
        .timeout(const Duration(seconds: 20));
    if (response.content.length > 2000) return [];
    final list = jsonDecode(response.content);
    if (list is! List) return [];
    return list
        .whereType<String>()
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty && v.length <= 120)
        .toSet()
        .take(5)
        .toList();
  } finally {
    client.close();
  }
}
