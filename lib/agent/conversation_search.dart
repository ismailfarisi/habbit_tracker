import 'semantic_index.dart';

/// A temporary view of a saved message. Never persist a second search index.
typedef RecallSource = ({
  String threadId,
  DateTime updated,
  List<Map<String, dynamic>> messages,
});

typedef RecallHit = ({
  String threadId,
  DateTime updated,
  int index,
  String text,
});

final _marks = RegExp(r'[\u0640\u064B-\u065F\u0670]');
final _alef = RegExp('[أإآ]');
final _spaces = RegExp(r'\s+');

String normalizeRecall(String input) => input
    .toLowerCase()
    .replaceAll(_marks, '')
    .replaceAll(_alef, 'ا')
    .replaceAll(_spaces, ' ')
    .trim();

/// Search only what the person wrote. Model replies, tool payloads and
/// unsent drafts are never candidate memories. Prefer phrases, then recency.
List<RecallHit> searchConversations(
  Iterable<RecallSource> sources,
  String query, {
  Iterable<String> expansions = const [],
}) {
  final phrase = normalizeRecall(query);
  if (phrase.isEmpty) return const [];
  final words = phrase.split(' ').toSet();
  final meaning = _concepts(phrase);
  final alternatives = expansions
      .map(normalizeRecall)
      .where((a) => a.isNotEmpty)
      .take(5)
      .toList();
  final ranked = <({RecallHit hit, int score})>[];
  for (final source in sources) {
    for (final (i, message) in source.messages.indexed) {
      final content = message['content'];
      if (message['role'] != 'user' || content is! String) continue;
      final normalized = normalizeRecall(content);
      final exact = words.every(normalized.contains);
      final related =
          !exact &&
          meaning.isNotEmpty &&
          _concepts(normalized).containsAll(meaning);
      final expanded =
          !exact &&
          !related &&
          alternatives.any((s) => s.split(' ').every(normalized.contains));
      if (!exact && !related && !expanded) continue;
      ranked.add((
        hit: (
          threadId: source.threadId,
          updated: source.updated,
          index: i,
          text: content,
        ),
        score: !exact
            ? (related ? -1 : -2)
            : normalized == phrase
            ? 2
            : normalized.contains(phrase)
            ? 1
            : 0,
      ));
    }
  }
  ranked.sort((a, b) {
    final score = b.score.compareTo(a.score);
    if (score != 0) return score;
    final date = b.hit.updated.compareTo(a.hit.updated);
    return date != 0 ? date : b.hit.index.compareTo(a.hit.index);
  });
  final seen = <String>{};
  return ranked
      .map((r) => r.hit)
      .where((h) => seen.add(h.text))
      .take(30)
      .toList();
}

/// Conservative bilingual concept matching. Unknown words stay required,
/// so a familiar term alone cannot satisfy an unrelated multi-word query.
const _conceptsByTerm = {
  'morning prayer': 'fajr',
  'dawn prayer': 'fajr',
  'salat al fajr': 'fajr',
  'الفجر': 'fajr',
  'فجر': 'fajr',
  'holy book': 'quran',
  'koran': 'quran',
  'قران': 'quran',
  'القران': 'quran',
  'recitation': 'recite',
  'reciting': 'recite',
  'تلاوة': 'recite',
  'bedtime': 'sleep',
  'sleeping': 'sleep',
  'asleep': 'sleep',
  'النوم': 'sleep',
  'نوم': 'sleep',
  'workout': 'exercise',
  'gym': 'exercise',
  'training': 'exercise',
  'رياضة': 'exercise',
  'hydration': 'water',
  'drinking water': 'water',
  'الماء': 'water',
  'waking up': 'wake',
  'wake up': 'wake',
  'woke up': 'wake',
  'getting up': 'wake',
  'استيقاظ': 'wake',
  'job': 'work',
  'office': 'work',
  'العمل': 'work',
  'delayed': 'late',
  'متاخر': 'late',
  'متاخرا': 'late',
  'brief': 'short',
  'concise': 'short',
  'مختصر': 'short',
};
final _punctuation = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
const _ignore = {
  'my',
  'the',
  'a',
  'an',
  'what',
  'did',
  'i',
  'about',
  'for',
  'me',
  'tell',
  'when',
  'was',
  'is',
  'how',
  'to',
  'of',
  'please',
  'do',
  'صلاة',
};
Set<String> _concepts(String text) {
  var s = ' ${text.replaceAll(_punctuation, ' ').trim()} ';
  for (final e in _conceptsByTerm.entries) {
    s = s.replaceAll(' ${e.key} ', ' ${e.value} ');
  }
  return s
      .split(' ')
      .where((w) => w.isNotEmpty && !_ignore.contains(w))
      .toSet();
}

/// Search a bounded snapshot. A vector hit never bypasses role filtering.
List<RecallHit> hybridSearch(
  List<RecallSource> sources,
  String query,
  List<String> expansions,
) {
  final lexical = searchConversations(sources, query, expansions: expansions);
  if (lexical.length >= 30 || query.trim().isEmpty) return lexical;
  final messages = <RecallHit>[];
  for (final source in sources) {
    for (final (i, m) in source.messages.indexed) {
      final text = m['content'];
      if (m['role'] == 'user' && text is String) {
        messages.add((
          threadId: source.threadId,
          updated: source.updated,
          index: i,
          text: text,
        ));
      }
    }
  }
  final seen = lexical.map((h) => h.text).toSet();
  final combined = [...lexical];
  try {
    final index = SemanticIndex(messages.map((m) => m.text));
    try {
      for (final id in index.nearest(query)) {
        if (seen.add(messages[id].text)) combined.add(messages[id]);
      }
    } finally {
      index.dispose();
    }
  } catch (_) {
    // Exact search remains available on hosts missing the native library.
    return lexical;
  }
  return combined.take(30).toList();
}
