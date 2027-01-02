import 'dart:convert';

import '../app_state.dart';
import '../logic/stats.dart';
import '../models.dart';
import 'recorded_patterns.dart';
import 'temporal_memory.dart';

enum MemoryField {
  name('What should the coach call you?', 48),
  style('How should the coach respond?', 160),
  routine('Routine or constraint', 200),
  priority('Current priority · expires in 30 days', 200);

  const MemoryField(this.label, this.limit);
  final String label;
  final int limit;
}

/// User-written slots only. No provider, imported chat or tool can write here.
class CoachMemory {
  final Map<MemoryField, (String, DateTime)> _entries;
  const CoachMemory.empty() : _entries = const {};
  CoachMemory._(this._entries);

  factory CoachMemory.decode(String? raw) {
    if (raw == null) return const CoachMemory.empty();
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final entries = <MemoryField, (String, DateTime)>{};
    for (final key in map.keys) {
      final field = MemoryField.values.byName(key);
      final value = map[key]['value'] as String;
      if (value.trim().isEmpty || value.runes.length > field.limit) {
        throw const FormatException('Invalid coach memory');
      }
      entries[field] = (value, DateTime.parse(map[key]['updated']).toUtc());
    }
    return CoachMemory._(entries);
  }

  String? encode() => _entries.isEmpty
      ? null
      : jsonEncode({
          for (final e in _entries.entries)
            e.key.name: {
              'value': e.value.$1,
              'updated': e.value.$2.toUtc().toIso8601String(),
            },
        });

  String value(MemoryField field) => _entries[field]?.$1 ?? '';

  DateTime? get expires =>
      _entries[MemoryField.priority]?.$2.add(const Duration(days: 30));

  CoachMemory edit(MemoryField field, String text, DateTime now) {
    final next = {..._entries};
    final clean = text.trim();
    if (clean.runes.length > field.limit) throw ArgumentError(field.name);
    if (clean.isEmpty) {
      next.remove(field);
    } else if (clean != value(field)) {
      next[field] = (clean, now.toUtc());
    }
    return CoachMemory._(next);
  }

  Map<String, String> active(DateTime now) => {
    for (final e in _entries.entries)
      if (e.key != MemoryField.priority || now.isBefore(expires!))
        e.key.name: e.value.$1,
  };
}

/// Project the live goal -> habit/task -> day relationships after access
/// filtering. Never persist a second copy of logs or interpret gaps as misses.
Map<String, Object> plannerMemory(
  AppState state,
  DateTime now, {
  required bool Function(String) habit,
  required bool Function(String) task,
}) {
  final days = List.generate(
    30,
    (i) => DateTime(now.year, now.month, now.day - i - 1),
  );
  final logs = days.map(state.logFor).toList();
  final habits = state.trackedHabits.where((h) => habit(h.id));
  return {
    'paired90DaysAssociationsOnly': associations(
      state.logs,
      now,
      (state.settings.sleepHours * 60).round(),
      [
        for (final h in habits.take(12))
          (
            id: h.id,
            title: String.fromCharCodes(h.title.runes.take(60)),
            done: (DateTime d) => habitDoneOn(state.logs, h, d),
          ),
      ],
    ),
    'observations30Days': recordedPatterns(
      logs,
      state.settings.wakeTime.hour * 60 + state.settings.wakeTime.minute,
    ),
    'through': dayKey(days.first),
    'window': 'Previous 7 and 30 complete local days, check-ins only',
    'wakeLogs': [
      for (final n in [7, 30])
        logs.take(n).where((l) => l.wakeAt != null).length,
    ],
    'prayerLogs': {
      for (final name in prayerNames)
        name: [
          for (final n in [7, 30])
            logs.take(n).where((l) => l.prayers.contains(name)).length,
        ],
    },
    'activeHabitCount': habits.length,
    'habitSample': [
      for (final h in habits.take(8))
        {
          'title': String.fromCharCodes(h.title.runes.take(60)),
          'completed': [
            for (final n in [7, 30])
              days.take(n).where((d) => habitDoneOn(state.logs, h, d)).length,
          ],
        },
    ],
    'trackedTaskCount': state.trackedTasks.where((t) => task(t.id)).length,
  };
}
