import 'dart:convert';

/// A separate copy made by the person. Chat update time is the only
/// historical timestamp in legacy transcripts.
class Episode {
  final String text;
  final DateTime updated;
  final DateTime saved;
  const Episode(this.text, this.updated, this.saved);

  static const limit = 5000;
  static const maxChars = 1500;
  static List<Episode> decode(String? raw) {
    if (raw == null) return [];
    final rows = jsonDecode(raw) as List;
    if (rows.length > limit) throw const FormatException('Invalid archive');
    return [
      for (final row in rows)
        Episode(
          row['text'] as String,
          DateTime.parse(row['updated']).toLocal(),
          DateTime.parse(row['saved']).toLocal(),
        ),
    ];
  }

  static String encode(List<Episode> entries) {
    if (entries.length > limit ||
        entries.any((e) => e.text.isEmpty || e.text.length > maxChars)) {
      throw const FormatException('Archive size exceeded');
    }
    return jsonEncode([
      for (final e in entries)
        {
          'text': e.text,
          'updated': e.updated.toUtc().toIso8601String(),
          'saved': e.saved.toUtc().toIso8601String(),
        },
    ]);
  }
}
