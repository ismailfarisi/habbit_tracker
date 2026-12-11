import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/app_state.dart';
import 'package:habit_tracker/models.dart';
import 'package:habit_tracker/screens/progress_screen.dart';
import 'package:habit_tracker/screens/settings_screen.dart';
import 'package:habit_tracker/services/screen_time.dart';

import 'support.dart';

class FakeScreenTime implements ScreenTime {
  bool access = false;
  bool hasWellbeing = true;
  int accessOpened = 0, timersOpened = 0;
  List<AppUsage> apps = [];

  @override
  bool get supported => true;

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<void> openUsageAccessSettings() async => accessOpened++;

  @override
  Future<TimersOpened> openAppTimers() async {
    timersOpened++;
    return hasWellbeing ? TimersOpened.wellbeing : TimersOpened.settings;
  }

  @override
  Future<List<AppUsage>> today({int limit = 10}) async => access ? apps.take(limit).toList() : const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState state;
  late FakeScreenTime screen;

  setUp(() async {
    mockPlugins();
    screen = FakeScreenTime();
    ScreenTime.instance = screen;
    state = await loadState();
  });

  tearDown(() => ScreenTime.instance = ChannelScreenTime());

  test('settings from the old app blocker load and are dropped on save', () {
    final s = Settings.fromJson({
      'focusEnabled': true,
      'focusApps': [
        {'package': 'com.instagram.android', 'name': 'Instagram', 'limitMin': 20},
      ],
      'focusStrict': true,
    });
    final saved = jsonEncode(s.toJson());
    expect(saved, isNot(contains('focus')));
  });

  testWidgets('Screen time page: Digital Wellbeing, then usage once access is allowed', (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SettingsScreen(state: state))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Screen time'));
    await tester.pumpAndSettle();

    expect(find.textContaining("doesn't get in the way of banking apps"), findsOneWidget);
    await tester.tap(find.text('Set app timers'));
    await tester.pumpAndSettle();
    expect(screen.timersOpened, 1);

    screen.hasWellbeing = false;
    await tester.tap(find.text('Bedtime mode'));
    await tester.pumpAndSettle();
    expect(screen.timersOpened, 2);
    expect(find.textContaining("Digital Wellbeing wasn't found"), findsOneWidget);

    expect(find.byKey(const Key('usage-access')), findsOneWidget);
    await tester.tap(find.text('Allow usage access'));
    expect(screen.accessOpened, 1);

    screen
      ..access = true
      ..apps = [
        const AppUsage('com.google.android.youtube', 'YouTube', Duration(minutes: 65), 6),
        const AppUsage('com.instagram.android', 'Instagram', Duration(minutes: 12), 1),
      ];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('usage-access')), findsNothing);
    expect(find.text('1 h 17 min in your top 2 apps'), findsOneWidget);
    expect(find.text('1 h 5 min'), findsOneWidget);
    expect(find.text('Opened 6 times'), findsOneWidget);
    expect(find.text('Opened 1 time'), findsOneWidget);
  });

  testWidgets('Progress shows screen time only with usage access', (tester) async {
    tester.view.physicalSize = const Size(420, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    screen.apps = [const AppUsage('com.google.android.youtube', 'YouTube', Duration(minutes: 31), 6)];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProgressScreen(state: state))));
    await tester.pumpAndSettle();
    expect(find.text('Screen time today'), findsNothing);

    screen.access = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ProgressScreen(state: state))));
    await tester.pumpAndSettle();
    expect(find.text('Screen time today'), findsOneWidget);
    expect(find.text('Opened 6 times'), findsOneWidget);
  });

  test('fmtUsage', () {
    expect(fmtUsage(const Duration(minutes: 45)), '45 min');
    expect(fmtUsage(const Duration(minutes: 60)), '1 h');
    expect(fmtUsage(const Duration(minutes: 95)), '1 h 35 min');
  });
}
