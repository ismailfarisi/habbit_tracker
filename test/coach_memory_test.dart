import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/agent/coach_access.dart';
import 'package:habit_tracker/agent/coach_memory.dart';
import 'package:habit_tracker/goals/goal.dart';
import 'package:habit_tracker/habits/habit.dart';
import 'package:habit_tracker/logic/stats.dart';
import 'package:habit_tracker/models.dart';
import 'package:habit_tracker/screens/chat_screen.dart';
import 'package:habit_tracker/services/openrouter.dart';
import 'package:http/testing.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    mockPlugins();
    FlutterSecureStorage.setMockInitialValues({});
  });

  final now = DateTime.utc(2027, 1, 2);
  final profile = const CoachMemory.empty().edit(MemoryField.name, 'Nora', now);

  test('replace, forget, limit, and expire only temporary context', () {
    final memory = profile
        .edit(MemoryField.priority, 'Exam', now)
        .edit(MemoryField.name, 'Nour', now.add(const Duration(days: 15)));
    final restored = CoachMemory.decode(memory.encode());
    expect(
      restored.active(now.add(const Duration(days: 29)))['priority'],
      'Exam',
    );
    expect(restored.active(now.add(const Duration(days: 30))), {
      'name': 'Nour',
    });
    expect(profile.edit(MemoryField.name, ' ', now).encode(), isNull);
    expect(
      () => profile.edit(MemoryField.name, 'a' * 49, now),
      throwsArgumentError,
    );
    expect(() => CoachMemory.decode('{'), throwsFormatException);
  });

  test('profile survives secure read, not app export or reset', () async {
    final s = await loadState();
    await s.storage.saveCoachMemory(profile);
    expect((await s.storage.loadCoachMemory()).value(MemoryField.name), 'Nora');
    expect(s.storage.exportJson(includeChat: true), isNot(contains('Nora')));
    await s.storage.clearAll();
    expect((await s.storage.loadCoachMemory()).encode(), isNull);
  });

  test(
    'live calendar windows exclude today and unshared goal records',
    () async {
      final s = await loadState();
      s.habits = [
        HabitDef(id: 'hidden', title: 'Private habit'),
        HabitDef(id: 'visible', title: 'Reading'),
      ];
      s.goals.add(
        Goal(
          id: 'g',
          title: 'Private goal',
          start: '2026-01-01',
          end: '2027-12-31',
          habitIds: ['hidden'],
        ),
      );
      for (final i in [0, 1, 7, 8, 30, 31]) {
        s.logs[dayKey(DateTime(2027, 1, 2 - i))] = DayLog(prayers: {'Fajr'});
      }
      expect(CoachAccess(s).context(now), isEmpty);
      final access = CoachAccess(s, planner: true);
      expect(access.context(now), contains('"Fajr":[2,4]'));
      expect(access.context(now), contains('Reading'));
      expect(access.context(now), isNot(contains('Private')));
      s.logs.clear();
      expect(access.context(now), contains('"Fajr":[0,0]'));
    },
  );

  test(
    'provider payload drops shared facts and replies on reopen and revoke',
    () async {
      final s = await loadState();
      s.apiKey = 'sk-or-v1-synthetic-test-key-0001';
      final requests = <String>[];
      final chat = AgUiChat(
        s,
        client: () => OpenRouterClient(
          apiKey: s.apiKey,
          model: 'm',
          client: MockClient.streaming((request, body) async {
            requests.add(await utf8.decoder.bind(body).join());
            return sse([
              {'content': 'Hello Nora'},
            ]);
          }),
        ),
      );
      addTearDown(chat.dispose);
      chat.share(
        money: CoachMoney.none,
        planner: false,
        otherGoals: {},
        memory: profile,
      );
      await chat.send('What do you know about me?');
      expect(requests.single, contains('Nora'));
      final id = chat.threadId;
      chat.newChat();
      chat.open(id);
      await chat.send('Again');
      expect(requests.last, isNot(contains('Nora')));
      chat.share(
        money: CoachMoney.none,
        planner: false,
        otherGoals: {},
        memory: profile,
      );
      await chat.send('Once more');
      chat.share(money: CoachMoney.none, planner: false, otherGoals: {});
      await chat.send('Start over');
      expect(requests, hasLength(4));
      expect(requests.last, isNot(contains('Nora')));
    },
  );

  testWidgets('editing is local until shared and correcting revokes access', (
    tester,
  ) async {
    final s = await loadState();
    final chat = AgUiChat(s);
    addTearDown(chat.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatScreen(state: s, chat: chat),
        ),
      ),
    );
    Future<void> tap(Finder item) async {
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    for (final name in ['Nora', 'Noor']) {
      await tap(find.byKey(const Key('chat-context')));
      await tap(find.text('Edit memory'));
      await tester.enterText(find.byType(TextField).first, name);
      await tap(find.text('Save on device'));
      expect(chat.access.memory, isNull);
      await tap(find.text('Coach memory'));
      await tap(find.text('Done'));
      expect(chat.systemPrompt, contains(name));
    }
    expect(chat.systemPrompt, isNot(contains('Nora')));
  });
}
