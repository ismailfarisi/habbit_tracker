import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../finance/money_screen.dart';

import '../app_state.dart';
import '../habits/habit.dart';
import '../logic/stats.dart';
import '../models.dart';
import '../widgets/add_habit_sheet.dart';
import '../widgets/task_editor.dart';
import '../widgets/voice_input_button.dart';
import 'habit_detail_screen.dart';
import 'tasks_screen.dart';
import '../widgets/adaptive.dart';
import '../goals/goals_card.dart';
import 'calendar_screen.dart';
import 'home_screen.dart';

/// The Plan tab: the coach entry, the habit list (add from template, edit,
/// archive) and the task lists.
class PlanScreen extends StatefulWidget {
  final AppState state;
  const PlanScreen({super.key, required this.state});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

enum _CreateChoice { goal, practice, task, voiceTask }

class _PlanScreenState extends State<PlanScreen> {
  AppState get state => widget.state;

  void _openCoach() => state.requestedTab.value = HomeScreen.chatTab;

  String _monthlySpending(DateTime now) {
    final f = state.finance;
    final budget = f.budgets.values.fold(0, (a, b) => a + b);
    return 'Spent ${f.fmt(f.month(now).spent)} this month${budget > 0 ? ' of ${f.fmt(budget)}' : ''}';
  }

  Future<void> _create() async {
    final choice = await showModalBottomSheet<_CreateChoice>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Create', style: Theme.of(c).textTheme.titleLarge),
        ),
        ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Goal'),
          subtitle: const Text('An outcome to work towards, like memorising Al-Mulk.'),
          onTap: () => Navigator.pop(c, _CreateChoice.goal)),
        ListTile(leading: const Icon(Icons.repeat), title: const Text('Practice'),
          subtitle: const Text('Something you repeat, like practising every morning.'),
          onTap: () => Navigator.pop(c, _CreateChoice.practice)),
        ListTile(leading: const Icon(Icons.check_box_outlined), title: const Text('Task'),
          subtitle: const Text('One action, like calling the supplier on Friday.'),
          trailing: IconButton(key: const Key('voice-task'), tooltip: 'Speak a task', icon: const Icon(Icons.mic),
            onPressed: () => Navigator.pop(c, _CreateChoice.voiceTask)),
          onTap: () => Navigator.pop(c, _CreateChoice.task)),
      ])),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case _CreateChoice.goal: startPlanGoal(context, state);
      case _CreateChoice.practice: await showAddHabitSheet(context, state);
      case _CreateChoice.task || _CreateChoice.voiceTask:
        await showTaskEditor(context, state, dictate: choice == _CreateChoice.voiceTask);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final now = DateTime.now();
        final shortcut = MediaQuery.sizeOf(context).width < 360
            ? compactButton.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 7)))
            : compactButton;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            _PlanWeek(state: state, now: now),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.spaceBetween, children: [
                FilledButton.icon(
                  style: shortcut, onPressed: _create,
                  icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Create'),
                ),
                FilledButton.tonalIcon(
                  style: shortcut, onPressed: _openCoach,
                  icon: const Icon(Icons.auto_awesome_outlined), label: const Text('Coach'),
                ),
                OutlinedButton.icon(
                  key: const Key('open-money'), style: shortcut,
                  onPressed: () => openMoney(context, state),
                  icon: const Icon(Icons.account_balance_wallet_outlined), label: const Text('Money'),
                ),
              ]),
            ),
            TaskSections(state: state),
            _HabitsCard(state: state),
            GoalsCard(state: state, showCreate: false),
            if (!state.finance.isEmpty)
              TextButton.icon(
                onPressed: () => openMoney(context, state),
                icon: const Icon(Icons.account_balance_wallet_outlined),
                label: Text(_monthlySpending(now)),
              ),
          ],
        );
      },
    );
  }
}

class _PlanWeek extends StatelessWidget {
  final AppState state;
  final DateTime now;
  const _PlanWeek({required this.state, required this.now});

  void _open(BuildContext context, [DateTime? day]) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => CalendarScreen(state: state, initialDay: day)),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final week = [for (var i = 1; i <= 7; i++) DateTime(now.year, now.month, now.day + i - now.weekday)];
    final scale = MediaQuery.textScalerOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xff003637), Color(0xff08605b)]),
      ),
      child: Column(children: [
        Row(children: [
          const SizedBox(width: 10),
          Expanded(child: Text(DateFormat.yMMMM().format(now),
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: Colors.white))),
          IconButton(
            key: const Key('open-calendar'), tooltip: 'Calendar',
            onPressed: () => _open(context),
            icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
          ),
        ]),
        LayoutBuilder(builder: (context, box) {
          final width = scale.scale(36).clamp(48.0, double.infinity);
          final fit = box.maxWidth >= width * 7;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: now.weekday > DateTime.thursday,
            child: Row(children: [
            for (final day in week)
              SizedBox(width: fit ? box.maxWidth / 7 - .01 : width, child: Builder(builder: (context) {
                final selected = DateUtils.isSameDay(day, now);
                final info = calendarDay(state, day, now);
                final marked = info.tasks > 0 || info.milestones.isNotEmpty;
                final ink = selected ? const Color(0xff003637) : Colors.white;
                return Semantics(
                  label: '${DateFormat.yMMMMEEEEd().format(day)}, ${info.tasks} tasks, ${info.milestones.length} milestones',
                  selected: selected, button: true, excludeSemantics: true, onTap: () => _open(context, day),
                  child: Material(
                    color: selected ? const Color(0xffb4f2d2) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      key: ValueKey('plan-day-${dayKey(day)}'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _open(context, day),
                      child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: [
                        Text(DateFormat.E().format(day).toUpperCase(), style: text.labelSmall?.copyWith(color: ink, letterSpacing: .3)),
                        Text('${day.day}', style: text.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Icon(Icons.circle, size: 5, color: marked ? (selected ? ink : const Color(0xffffd2a0)) : Colors.transparent),
                      ])),
                    ),
                  ),
                );
              })),
          ]));
        }),
      ]),
    );
  }
}

class _HabitsCard extends StatelessWidget {
  final AppState state;
  const _HabitsCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final active = state.activeHabits.where((h) => state.goalFor(h.id) == null).toList();
    final archived = state.habits.where((h) => h.archived).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(Icons.repeat_rounded, color: t.colorScheme.primary, size: 21),
              const SizedBox(width: 8),
              Expanded(child: Text('Habits${active.isEmpty ? '' : ' · ${active.length}'}',
                style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 18))),
              IconButton(tooltip: 'Create a practice', onPressed: () => showAddHabitSheet(context, state),
                icon: const Icon(Icons.add_rounded)),
            ]),
            if (active.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No habits yet. Tap + to choose a practice.'),
              ),
            for (final h in active) _HabitTile(state: state, habit: h),
            if (archived.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Archived · ${archived.length}', style: t.textTheme.bodyMedium),
                children: [for (final h in archived) _HabitTile(state: state, habit: h)],
              ),
          ],
        ),
      ),
    );
  }
}

class _HabitTile extends StatelessWidget {
  final AppState state;
  final HabitDef habit;
  const _HabitTile({required this.state, required this.habit});

  Future<void> _delete(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete "${habit.title}"?',
      message: 'The habit is removed. Days you already logged stay in your history.',
      confirm: 'Delete',
      destructive: true,
    );
    if (ok) await state.deleteHabit(habit.id);
  }

  @override
  Widget build(BuildContext context) {
    final streak = habitStreak(state.logs, habit).current;
    final schedule = habit.isDaily ? ['Daily', ?habit.reminder].join(' · ') : habit.describeSchedule();
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final (icon, color, ink) = switch (habit.emoji) {
      '💧' => (Icons.water_drop_outlined, theme.brightness == Brightness.dark ? const Color(0xff193f50) : const Color(0xffd9eefc),
        theme.brightness == Brightness.dark ? const Color(0xff9edafe) : const Color(0xff165d85)),
      '📖' => (Icons.menu_book_rounded, c.primaryContainer, c.onPrimaryContainer),
      '🏃' => (Icons.directions_run_rounded, c.tertiaryContainer, c.onTertiaryContainer),
      '🗣️' => (Icons.record_voice_over_outlined, c.secondaryContainer, c.onSecondaryContainer),
      _ => (null, c.surfaceContainerHigh, c.onSurface),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 42, height: 42, alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
        child: icon == null ? Text(habit.emoji, style: const TextStyle(fontSize: 21)) : Icon(icon, color: ink),
      ),
      title: Text(habit.title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
      subtitle: Text([schedule, if (!habit.archived && streak > 0) '$streak-day streak'].join(' · '), style: theme.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant)),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HabitDetailScreen(state: state, habitId: habit.id),
        ),
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Habit options',
        onSelected: (v) {
          switch (v) {
            case 'edit':
              showHabitEditor(context, state, habit);
            case 'archive':
              state.archiveHabit(habit.id);
            case 'restore':
              state.archiveHabit(habit.id, archived: false);
            case 'delete':
              _delete(context);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('Edit')),
          if (habit.archived) ...[
            const PopupMenuItem(value: 'restore', child: Text('Restore')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ] else
            const PopupMenuItem(value: 'archive', child: Text('Archive')),
        ],
      ),
    );
  }
}

/// Edits a habit's name, icon, target, schedule, reminder and streak rule.
Future<void> showHabitEditor(BuildContext context, AppState state, HabitDef habit) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _HabitEditor(state: state, habit: habit),
    ),
  );
}

class _HabitEditor extends StatefulWidget {
  final AppState state;
  final HabitDef habit;
  const _HabitEditor({required this.state, required this.habit});

  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  late final _h = widget.habit.copy();
  late final _title = TextEditingController(text: _h.title);
  late final _emoji = TextEditingController(text: _h.emoji);
  late final _target = TextEditingController(text: _fmtNum(_h.target));
  late final _unit = TextEditingController(text: _h.unit);

  static String _fmtNum(num n) => n == n.roundToDouble() ? n.toInt().toString() : n.toString();

  bool get _hasTarget => _h.kind != HabitKind.check;

  @override
  void dispose() {
    for (final c in [_title, _emoji, _target, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickReminder() async {
    final t = await showTimePicker(
      context: context,
      initialTime: parseHm(_h.reminder ?? '', fallback: const TimeOfDay(hour: 8, minute: 0)),
    );
    if (t != null) setState(() => _h.reminder = fmtHm(t));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    _h.title = title;
    if (_emoji.text.trim().isNotEmpty) _h.emoji = _emoji.text.trim();
    final target = num.tryParse(_target.text.trim());
    if (_hasTarget && target != null && target > 0) _h.target = target;
    if (_hasTarget) _h.unit = _unit.text.trim();
    if (_h.weekdays.length == 7) _h.weekdays = [];
    final nav = Navigator.of(context);
    await widget.state.upsertHabit(_h);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final daily = _h.weekdays.isEmpty;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text('Edit habit', style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 72,
                child: TextField(
                  controller: _emoji,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(labelText: 'Icon', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _title,
                  decoration: InputDecoration(
                    labelText: 'Name',
                    border: const OutlineInputBorder(),
                    suffixIcon: VoiceInputButton(key: const Key('habit-name-voice'), controller: _title),
                  ),
                ),
              ),
            ],
          ),
          if (_hasTarget) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _target,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Daily target', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: const InputDecoration(labelText: 'Unit', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text('Days', style: t.textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              FilterChip(
                label: const Text('Every day'),
                selected: daily,
                onSelected: (_) => setState(() => _h.weekdays = []),
              ),
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(weekdayShort[d - 1][0].toUpperCase() + weekdayShort[d - 1].substring(1)),
                  selected: !daily && _h.weekdays.contains(d),
                  onSelected: (on) => setState(() {
                    final days = daily ? <int>[] : List.of(_h.weekdays);
                    on ? days.add(d) : days.remove(d);
                    _h.weekdays = days..sort();
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.alarm),
            title: const Text('Reminder'),
            subtitle: Text(_h.reminder ?? 'None'),
            onTap: _pickReminder,
            trailing: _h.reminder == null
                ? null
                : IconButton(
                    tooltip: 'Remove reminder',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _h.reminder = null),
                  ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Forgiving streak'),
            subtitle: const Text('One missed day keeps the streak; two in a row break it'),
            value: _h.streakRule == StreakRule.neverMissTwice,
            onChanged: (v) => setState(() => _h.streakRule = v ? StreakRule.neverMissTwice : StreakRule.strict),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
