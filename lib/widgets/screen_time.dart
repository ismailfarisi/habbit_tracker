import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../logic/sleep.dart';
import '../logic/stats.dart';
import '../services/screen_time.dart';
import 'adaptive.dart';

/// Loads today's usage and reloads it whenever the app comes back to the
/// front, e.g. after granting Usage access.
mixin _UsageLoader<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  bool? access;
  List<AppUsage> usage = const [];
  int get usageLimit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final st = ScreenTime.instance;
    if (!st.supported) return;
    var ok = false;
    var apps = const <AppUsage>[];
    try {
      ok = await st.hasAccess();
      if (ok) apps = await st.today(limit: usageLimit);
    } on PlatformException {
      // Leave usage empty when Android cannot report it.
    }
    if (mounted) {
      setState(() {
        access = ok;
        usage = apps;
      });
    }
  }
}

Widget _appIcon(AppUsage a) =>
    a.icon == null ? const Icon(Icons.apps) : Image.memory(a.icon!, width: 32, height: 32);

/// Settings → Screen time: hands limits and bedtime to Digital Wellbeing and
/// shows today's most used apps.
class ScreenTimeSettingsSection extends StatefulWidget {
  final AppState state;
  const ScreenTimeSettingsSection({super.key, required this.state});

  @override
  State<ScreenTimeSettingsSection> createState() => _ScreenTimeSettingsSectionState();
}

class _ScreenTimeSettingsSectionState extends State<ScreenTimeSettingsSection>
    with WidgetsBindingObserver, _UsageLoader {
  @override
  int get usageLimit => 10;

  Future<void> _openTimers() async {
    final opened = await ScreenTime.instance.openAppTimers();
    if (opened == TimersOpened.settings && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Digital Wellbeing wasn\'t found. Look for "Digital Wellbeing" or "Screen time" in Settings.'),
      ));
    }
  }

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      t,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!ScreenTime.instance.supported) {
      return const ListTile(
        leading: Icon(Icons.phone_iphone),
        title: Text('Set up Screen Time on iPhone'),
        subtitle: Text('Open Settings → Screen Time → App & Website Activity. Use App Limits for daily limits, '
            'Downtime for sleep hours, and Always Allowed for essential apps.'),
      );
    }
    final t = Theme.of(context);
    final s = widget.state.settings;
    final day = dateOnly(DateTime.now());
    final fmt = MediaQuery.alwaysUse24HourFormatOf(context) ? DateFormat.Hm() : DateFormat.jm();
    final window = '${fmt.format(bedtimeFor(s, day))} – ${fmt.format(wakeGoalOn(s, day))}';
    final total = usage.fold(Duration.zero, (sum, a) => sum + a.time);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            'Use your phone\'s Digital Wellbeing to limit apps you lose time in. It\'s built into Android, '
            'so it works reliably and doesn\'t get in the way of banking apps.',
            style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.hourglass_bottom),
          title: const Text('Set app timers'),
          subtitle: const Text('Digital Wellbeing → Dashboard → tap an app → App timer'),
          trailing: const Icon(Icons.open_in_new),
          onTap: _openTimers,
        ),
        ListTile(
          leading: const Icon(Icons.bedtime_outlined),
          title: const Text('Bedtime mode'),
          subtitle: Text('Digital Wellbeing → Bedtime mode. Set it to $window to match your wake-up time and sleep goal.'),
          trailing: const Icon(Icons.open_in_new),
          onTap: _openTimers,
        ),
        _header('Today'),
        if (access == false)
          Card(
            key: const Key('usage-access'),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: t.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('See your screen time here', style: t.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Allow Usage access to show how long you spent in each app today. It only shows app times, '
                    'never what\'s on the screen, and nothing leaves your phone.',
                    style: t.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: compactButton,
                    onPressed: ScreenTime.instance.openUsageAccessSettings,
                    child: const Text('Allow usage access'),
                  ),
                ],
              ),
            ),
          )
        else if (access == true && usage.isEmpty)
          const ListTile(title: Text('No app used for a minute or more yet today'))
        else if (access == true) ...[
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: Text('${fmtUsage(total)} in your top ${usage.length} ${usage.length == 1 ? 'app' : 'apps'}'),
          ),
          for (final a in usage)
            ListTile(
              key: ValueKey('usage-${a.package}'),
              leading: _appIcon(a),
              title: Text(a.name),
              subtitle: Text('Opened ${a.opens} ${a.opens == 1 ? 'time' : 'times'}'),
              trailing: CountBadge(fmtUsage(a.time)),
            ),
        ],
      ],
    );
  }
}

/// Progress → Screen time today: the most used apps, once Usage access is on.
class ScreenTimeCard extends StatefulWidget {
  const ScreenTimeCard({super.key});

  @override
  State<ScreenTimeCard> createState() => _ScreenTimeCardState();
}

class _ScreenTimeCardState extends State<ScreenTimeCard> with WidgetsBindingObserver, _UsageLoader {
  @override
  int get usageLimit => 5;

  @override
  Widget build(BuildContext context) {
    if (access != true || usage.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    final total = usage.fold(Duration.zero, (sum, a) => sum + a.time);
    final most = usage.first.time;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Screen time today', style: t.textTheme.titleMedium)),
                CountBadge(fmtUsage(total)),
              ],
            ),
            for (final a in usage) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text(a.name, style: t.textTheme.bodyLarge)),
                  Text(fmtUsage(a.time)),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: most.inSeconds == 0 ? 0 : a.time.inSeconds / most.inSeconds,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 4),
              Text(
                'Opened ${a.opens} ${a.opens == 1 ? 'time' : 'times'}',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
