import 'coach_memory.dart';
import 'local_encoder.dart';
import 'conversation_search.dart';

typedef Proposal = ({
  MemoryField field,
  String value,
  String evidence,
  DateTime updated,
  int mentions,
});

final _facts = <MemoryField, RegExp>{
  MemoryField.name: RegExp(
    r"^(?:my name is|call me|i go by|اسمي)\s+([\p{L}\p{M} '-]{1,48})$",
    unicode: true,
    caseSensitive: false,
  ),
  MemoryField.style: RegExp(
    r'^(?:i prefer|please use|please give me|i like|keep your replies|أفضل|افضل)\s+(.+)$',
    caseSensitive: false,
  ),
  MemoryField.priority: RegExp(
    r'^(?:my (?:current )?(?:priority|goal) is|i want to|i am focusing on|my aim is|i.m working towards|i plan to|هدفي|أريد أن)\s+(.+)$',
    caseSensitive: false,
  ),
  MemoryField.routine: RegExp(
    r'^((?:I (?:usually|always|work|wake up|struggle with|have trouble|go to bed|cannot|can.t|no longer|tend to)|most (?:days|mornings|evenings|nights)|every (?:day|morning|evening|night)|on weekdays|on weekends) .+|عادةً? .+)$',
    caseSensitive: false,
  ),
};
final _sensitive = RegExp(
  r'@|https?://|\d{5}|password|secret|token|api key|sk-|otp|pin code|passcode|credit card|bank|salary|income|debt|account number|private key|كلمة المرور',
  caseSensitive: false,
);

// Classify implicit routine statements by similarity to local activity
// anchors. Keep the exact wording, including negations, as the evidence.
final _anchors = [
  'sleep rest',
  'wake alarm',
  'workout exercise',
  'reading Quran',
  'job work',
  'study learning',
  'phone distraction',
  'procrastination focus',
  'morning prayer',
].map(LocalEncoder.encode).toList();
bool _routine(String sentence) {
  if (!RegExp(
    r"^(?:I |I'm |My |أنا |انا |عندي )",
    caseSensitive: false,
  ).hasMatch(sentence)) {
    return false;
  }
  if (RegExp(
    r"\b(?:if|maybe|might|please|would|could|should|yesterday|tomorrow|today)\b",
    caseSensitive: false,
  ).hasMatch(sentence)) {
    return false;
  }
  final v = LocalEncoder.encode(sentence);
  return _anchors.any((a) => LocalEncoder.cosine(v, a) >= 0.78);
}

/// Suggestions are derived on demand and never written until the user saves.
/// A chat's last update is not necessarily the date of the statement.
List<Proposal> suggestions(Iterable<RecallSource> sources, CoachMemory memory) {
  final grouped = <(MemoryField, String), Proposal>{};
  for (final source in sources) {
    for (final m in source.messages.reversed) {
      final text = m['content'];
      if (m['role'] != 'user' ||
          text is! String ||
          text.length > 600 ||
          _sensitive.hasMatch(text) ||
          text.contains('Earlier message for context only:')) {
        continue;
      }
      for (final sentence in text.split(RegExp(r'[.!\n。]+'))) {
        if (sentence.contains('?') || sentence.contains('؟')) continue;
        for (final e in _facts.entries) {
          final value =
              e.value.firstMatch(sentence.trim())?.group(1)?.trim() ??
              (e.key == MemoryField.routine &&
                      !_facts.values.any((p) => p.hasMatch(sentence.trim())) &&
                      _routine(sentence.trim())
                  ? sentence.trim()
                  : null);
          if (value == null ||
              value.isEmpty ||
              value.runes.length > e.key.limit) {
            continue;
          }
          if (e.key == MemoryField.name &&
              RegExp(
                r'\b(?:tomorrow|at|when|after|and|please|later|back)\b',
                caseSensitive: false,
              ).hasMatch(value)) {
            continue;
          }
          final key = (e.key, normalizeRecall(value));
          if (normalizeRecall(memory.value(e.key)) == key.$2) continue;
          final old = grouped[key];
          final newer = old == null || source.updated.isAfter(old.updated);
          grouped[key] = (
            field: e.key,
            value: newer ? value : old.value,
            evidence: newer ? sentence.trim() : old.evidence,
            updated: newer ? source.updated : old.updated,
            mentions: (old?.mentions ?? 0) + 1,
          );
        }
      }
    }
  }
  final result = grouped.values.toList()
    ..sort((a, b) {
      final counts = b.mentions.compareTo(a.mentions);
      return counts != 0 ? counts : b.updated.compareTo(a.updated);
    });
  return [
    for (final f in MemoryField.values)
      ...result.where((p) => p.field == f).take(3),
  ];
}

/// Only save attributable personal statements, never an entire turn or a
/// pasted assistant answer. The user must opt into automatic capture first.
List<String> extractStatements(String text) {
  if (text.length > 600 ||
      _sensitive.hasMatch(text) ||
      text.contains('Earlier message for context only:')) {
    return [];
  }
  return [
    for (final sentence in text.split(RegExp(r'[.!\n。]+')))
      if (sentence.trim().isNotEmpty &&
          sentence.length <= 200 &&
          !RegExp(
            r'^(call me (tomorrow|at|when|later|back)|please (use|give me) my)',
            caseSensitive: false,
          ).hasMatch(sentence.trim()) &&
          !sentence.contains('?') &&
          !sentence.contains('؟') &&
          (_facts.values.any((pattern) => pattern.hasMatch(sentence.trim())) ||
              _routine(sentence.trim())))
        sentence.trim(),
  ].take(3).toList();
}
