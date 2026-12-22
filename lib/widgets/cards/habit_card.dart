import 'dart:convert';

import 'package:flutter/material.dart';

import '../../agent/habit_templates.dart';

import '../../agent/habit_surface.dart';
import '../../app_state.dart';
import '../../habits/habit.dart';
import '../../logic/stats.dart';
import '../../screens/habit_detail_screen.dart';
import 'section_card.dart';
import '../adaptive.dart';

/// One habit on Today for [day]. Agent-built habits and check, count and
/// metric habits show their A2UI surface inline; timed template habits
/// (duration, practice) show progress and open the habit screen to practise.
class HabitCard extends StatelessWidget {
  final AppState state;
  final HabitDef habit;
  final DateTime day;
  const HabitCard({super.key, required this.state, required this.habit, required this.day});

  /// Short progress label, e.g. "3/8 glasses", "5/15 min", "Done".
  static String progressLabel(HabitDef h, HabitEntry e) {
    String n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
    return switch (h.kind) {
      HabitKind.count => '${n(e.value ?? 0)}/${n(h.target)} ${h.unit}'.trim(),
      HabitKind.duration || HabitKind.practice => '${e.minutes ?? 0}/${n(h.target)} min',
      _ => habitDone(e, h) ? 'Done' : 'To do',
    };
  }

  void _open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => HabitDetailScreen(state: state, habitId: habit.id, day: day)),
      );

  @override
  Widget build(BuildContext context) {
    final entry = state.habitEntry(day, habit.id);
    // Only replace the original, unmodified templates. Custom surfaces may
    // have different actions, fields or increments and must render as stored.
    final template = switch (habit.templateId) {
      'water' => waterTemplate,
      'quran' => quranTemplate,
      _ => null,
    };
    if (template != null && !habit.createdByAi && habit.kind == template.kind &&
        jsonEncode(habit.uiSurface) == jsonEncode(surfaceMessage(template.components))) {
      return _quickEntry(context, entry, water: template == waterTemplate);
    }
    final timed = habit.kind == HabitKind.duration || habit.kind == HabitKind.practice;
    final compact = timed && !(habit.createdByAi && habit.uiSurface != null);
    return SectionCard(
      emoji: habit.emoji,
      icon: switch (habit.emoji) {
        '💧' => Icons.water_drop_outlined,
        '📖' => Icons.menu_book_rounded,
        '🏃' => Icons.directions_run_rounded,
        '🗣️' => Icons.record_voice_over_outlined,
        '🧾' => Icons.receipt_long_outlined,
        '🌿' => Icons.eco_outlined,
        '🏦' => Icons.account_balance_outlined,
        _ => null,
      },
      title: habit.title,
      onTitleTap: () => _open(context),
      trailing: CountBadge(progressLabel(habit, entry)),
      children: [
        if (compact) ...[
          LinearProgressIndicator(
            value: habitProgress(entry, habit),
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            FilledButton.icon(
              style: compactButton,
              onPressed: () => _open(context),
              icon: const Icon(Icons.play_arrow),
              label: Text(habit.kind == HabitKind.practice ? 'Practise' : 'Start'),
            ),
            OutlinedButton(
              style: compactButton,
              onPressed: () => state.logHabit(
                day,
                habit.id,
                entry.copy()..minutes = ((entry.minutes ?? 0) + 5).clamp(0, 24 * 60),
              ),
              child: const Text('+5 min'),
            ),
          ]),
        ] else
          HabitSurface(state, habit, day, key: ValueKey('surface-${habit.id}')),
      ],
    );
  }

  Widget _quickEntry(BuildContext context, HabitEntry entry, {required bool water}) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final count = entry.value ?? 0;
    void step(int delta) {
      final updated = state.habitEntry(day, habit.id).copy();
      final value = (updated.value ?? 0) + delta;
      updated.value = value < 0 ? 0 : value;
      state.logHabit(day, habit.id, updated);
    }

    final controls = Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton.filledTonal(
        tooltip: water ? 'Less' : 'Remove a page',
        onPressed: count > 0 ? () => step(-1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      IconButton.filled(
        tooltip: water ? 'More' : 'Add a page',
        onPressed: () => step(1),
        icon: const Icon(Icons.add_rounded),
      ),
    ]);
    final heading = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _open(context),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Row(children: [
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: water ? (theme.brightness == Brightness.dark ? const Color(0xff193f50) : const Color(0xffd9eefc)) : c.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(water ? Icons.water_drop_outlined : Icons.menu_book_rounded,
            color: water ? (theme.brightness == Brightness.dark ? const Color(0xff9edafe) : const Color(0xff165d85)) : c.onPrimaryContainer),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(habit.title, style: theme.textTheme.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
          Text(water ? progressLabel(habit, entry) : '$count ${count == 1 ? 'page' : 'pages'}',
            style: theme.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
        ])),
      ])),
    );
    return Card(child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 285 || MediaQuery.textScalerOf(context).scale(16) > 20) {
            return Column(children: [heading, controls]);
          }
          return Row(children: [Expanded(child: heading), controls]);
        }),
        if (water) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: habitProgress(entry, habit), minHeight: 7,
            color: theme.brightness == Brightness.dark ? const Color(0xff86caef) : const Color(0xff348bc2),
            borderRadius: BorderRadius.circular(7),
          ),
        ] else
          CheckboxListTile.adaptive(
            checkboxShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
            title: const Text('I read Quran today'),
            value: entry.done,
            onChanged: (value) => state.logHabit(day, habit.id, state.habitEntry(day, habit.id).copy()..done = value ?? false),
          ),
      ]),
    ));
  }

}
