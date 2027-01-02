import 'coach_memory.dart';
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
    r"^(?:my name is|call me|اسمي)\s+([\p{L}\p{M} '-]{1,48})$",
    unicode: true,
    caseSensitive: false,
  ),
  MemoryField.style: RegExp(
    r'^(?:i prefer|please use|please give me|أفضل|افضل)\s+(.+)$',
    caseSensitive: false,
  ),
  MemoryField.priority: RegExp(
    r'^(?:my (?:current )?(?:priority|goal) is|i want to|i am focusing on|هدفي|أريد أن)\s+(.+)$',
    caseSensitive: false,
  ),
  MemoryField.routine: RegExp(
    r'^(I (?:usually|always|work|wake up|struggle with|have trouble|go to bed|cannot|can.t|no longer) .+|عادةً? .+)$',
    caseSensitive: false,
  ),
};
final _sensitive = RegExp(
  r'@|https?://|\d{5}|password|secret|token|api key|sk-|otp|pin code|كلمة المرور',
  caseSensitive: false,
);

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
          final value = e.value.firstMatch(sentence.trim())?.group(1)?.trim();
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
