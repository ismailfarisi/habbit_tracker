import '../models.dart';
import '../logic/sleep.dart';
import '../logic/stats.dart';
import 'episode.dart';
import 'memory_insights.dart';
import 'coach_memory.dart';

/// A dated observation is distinct from an accepted current profile fact.
/// Edges can be rebuilt after a deletion without a secondary history of PII.
typedef FactEdge = ({
  String subject,
  String relation,
  String value,
  DateTime from,
  DateTime? until,
  int mentions,
});

class Timeline {
  final List<FactEdge> edges;
  Timeline(this.edges);

  factory Timeline.fromEpisodes(List<Episode> episodes) {
    final ordered = [...episodes]
      ..sort((a, b) => a.updated.compareTo(b.updated));
    final last = <String, int>{};
    final edges = <FactEdge>[];
    for (final e in ordered) {
      final candidates = suggestions([
        (
          threadId: '',
          updated: e.updated,
          messages: <Map<String, dynamic>>[
            {'role': 'user', 'content': e.text},
          ],
        ),
      ], const CoachMemory.empty());
      for (final c in candidates) {
        final relation = c.field.name;
        final previous = last[relation];
        if (previous != null) {
          final old = edges[previous];
          if (old.value.toLowerCase() == c.value.toLowerCase()) {
            edges[previous] = (
              subject: old.subject,
              relation: relation,
              value: old.value,
              from: old.from,
              until: null,
              mentions: old.mentions + 1,
            );
            continue;
          }
          edges[previous] = (
            subject: old.subject,
            relation: relation,
            value: old.value,
            from: old.from,
            until: e.updated,
            mentions: old.mentions,
          );
        }
        last[relation] = edges.length;
        edges.add((
          subject: 'self',
          relation: relation,
          value: c.value,
          from: e.updated,
          until: null,
          mentions: 1,
        ));
      }
    }
    return Timeline(edges);
  }

  Iterable<FactEdge> at(DateTime t) => edges.where(
    (e) => !e.from.isAfter(t) && (e.until == null || t.isBefore(e.until!)),
  );

  /// Time windows use local calendar boundaries, including daylight changes.
  List<String> summaries(List<Episode> entries, DateTime now) {
    final lines = <String>[];
    for (final (label, n) in [('Today', 1), ('7 days', 7), ('30 days', 30)]) {
      final start = DateTime(now.year, now.month, now.day - n + 1);
      final window = entries
          .where((e) => !e.updated.isBefore(start) && !e.updated.isAfter(now))
          .toList();
      if (window.isEmpty) continue;
      final facts = Timeline.fromEpisodes(
        window,
      ).at(now).map((e) => '${e.relation}: ${e.value}').take(4);
      lines.add(
        '$label · ${window.length} saved\n${facts.isEmpty ? 'No profile statements detected.' : facts.join(' · ')}',
      );
    }
    return lines;
  }
}

/// The caller supplies only permitted habit IDs. Compare days with explicit
/// check-ins and paired sleep records, never blank days or future dates.
List<String> associations(
  Map<String, DayLog> logs,
  DateTime now,
  int targetMinutes,
  List<({String id, String title, bool Function(DateTime) done})> visible,
) {
  final days = [
    for (int i = 1; i <= 90; i++) DateTime(now.year, now.month, now.day - i),
  ];
  final valid = days.where((d) => lastNightSleep(logs, d) != null).toList();
  final observations = <String>[];
  void compare(String label, bool? Function(DateTime) outcome) {
    int short = 0, rested = 0, shortYes = 0, restedYes = 0;
    for (final day in valid) {
      final result = outcome(day);
      if (result == null) continue;
      if (lastNightSleep(logs, day)!.inMinutes >= targetMinutes) {
        rested++;
        if (result) restedYes++;
      } else {
        short++;
        if (result) shortYes++;
      }
    }
    if (short >= 5 &&
        rested >= 5 &&
        (shortYes / short - restedYes / rested).abs() >= 0.25) {
      observations.add(
        '$label: $restedYes/$rested at or above current sleep target, $shortYes/$short below it.',
      );
    }
  }

  compare('On-time Fajr', (day) {
    final l = logs[dayKey(day)]!;
    if (!l.prayers.contains('Fajr') ||
        !prayerStatuses.contains(l.prayerStatus['Fajr'])) {
      return null;
    }
    return l.prayerStatus['Fajr'] == prayerOnTime;
  });
  for (final h in visible.take(12)) {
    compare(h.title, (day) {
      final entry = logs[dayKey(day)]!.habits[h.id];
      if (entry == null || entry.isEmpty) return null;
      return h.done(day);
    });
  }
  return observations.take(4).toList();
}
