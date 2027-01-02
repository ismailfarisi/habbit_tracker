import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'package:sqlite3/open.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/agent/coach_access.dart';
import 'package:habit_tracker/agent/coach_memory.dart';
import 'package:habit_tracker/agent/conversation_search.dart';
import 'package:habit_tracker/agent/episode.dart';
import 'package:habit_tracker/agent/memory_insights.dart';
import 'package:habit_tracker/agent/semantic_index.dart';
import 'package:habit_tracker/agent/temporal_memory.dart';
import 'package:habit_tracker/logic/stats.dart';
import 'package:habit_tracker/models.dart';
import 'package:habit_tracker/screens/chat_screen.dart';
import 'package:habit_tracker/services/memory_digest.dart';
import 'package:habit_tracker/services/memory_policy.dart';
import 'package:habit_tracker/services/memory_vault.dart';
import 'package:habit_tracker/services/openrouter.dart';
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';
import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isLinux) {
    open.overrideFor(
      OperatingSystem.linux,
      () => DynamicLibrary.open('libsqlite3.so.0'),
    );
  }
  const key = 'sk-or-v1-synthetic-test-key-0001';
  final now = DateTime(2027, 1, 2);
  final profile = const CoachMemory.empty().edit(MemoryField.name, 'Nora', now);
  setUp(() {
    mockPlugins();
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'local vector search covers paraphrases across languages, excludes tool and model replies',
    () {
      final index = SemanticIndex([
        'I keep procrastinating',
        'I cannot fall asleep',
        'I read the Quran',
      ]);
      addTearDown(index.dispose);
      expect(index.nearest('productivity'), [0]);
      expect(index.nearest('القران'), [2]);
      expect(index.nearest('insomnia'), [1]);
      expect(index.nearest('engine repairs'), isEmpty);
      final hits = hybridSearch(
        [
          (
            threadId: '1',
            updated: now,
            messages: <Map<String, dynamic>>[
              {'role': 'assistant', 'content': 'productivity'},
              {'role': 'tool', 'content': 'productivity'},
              {'role': 'user', 'content': 'I keep procrastinating'},
            ],
          ),
        ],
        'productivity',
        [],
      );
      expect(hits.single.index, 2);
    },
  );

  test(
    'file migration, concurrent append, encrypted bytes, corruption and reset',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/test.db';
      final vault = MemoryVault(path: path);
      final old = Episode('Private memory about friends', now, now);
      const secure = FlutterSecureStorage();
      await secure.write(
        key: 'coach.episodes.v1',
        value: Episode.encode([old]),
      );
      expect((await vault.load()).single.text, old.text);
      expect(await secure.read(key: 'coach.episodes.v1'), isNull);
      await Future.wait([
        for (final id in [1, 2])
          vault.append([Episode('Private $id', now, now)]),
      ]);
      final reopened = MemoryVault(path: path);
      expect(await reopened.load(), hasLength(3));
      expect(
        latin1.decode(await File(path).readAsBytes()),
        isNot(contains('Private')),
      );
      final db = sqlite3.open(path);
      db.execute('UPDATE episodes SET sealed=zeroblob(64) WHERE id=1');
      db.dispose();
      await expectLater(reopened.load(), throwsA(anything));
      await reopened.clear();
      expect(await File(path).exists(), isFalse);
      expect(await vault.load(), isEmpty);
    },
  );

  test(
    'temporal facts preserve corrections, half-open intervals and dated summaries',
    () async {
      final list = [
        for (final (day, name) in [(1, 'Nora'), (2, 'Nora'), (10, 'Rana')])
          Episode('Call me $name', DateTime(2026, 12, day), now),
      ];
      final graph = Timeline.fromEpisodes(list);
      expect(graph.at(DateTime(2026, 12, 9)).single.value, 'Nora');
      expect(graph.at(DateTime(2026, 12, 10)).single.value, 'Rana');
      expect(graph.edges.first.mentions, 2);
      final cache = DigestCache();
      final snapshot = await cache.refresh(list, DateTime(2026, 12, 10));
      expect(snapshot!.periods, hasLength(3));
      final work = cache.refresh(List.filled(40, list.first), now);
      cache.invalidate();
      expect(await work, isNull);
      expect(cache.current, isNull);
    },
  );

  test('paired trends require two sufficiently evidenced groups', () {
    final logs = <String, DayLog>{};
    for (int i = 1; i <= 10; i++) {
      final day = DateTime(now.year, now.month, now.day - i);
      final wake = day.add(const Duration(hours: 7));
      final d = logs.putIfAbsent(dayKey(day), DayLog.new);
      d.wakeAt = wake;
      d.prayers.add('Fajr');
      d.prayerStatus['Fajr'] = i <= 5 ? prayerOnTime : prayerLate;
      logs
          .putIfAbsent(
            dayKey(DateTime(day.year, day.month, day.day - 1)),
            DayLog.new,
          )
          .bedtimeAt = wake.subtract(
        Duration(hours: i <= 5 ? 8 : 5),
      );
    }
    expect(associations(logs, now, 420, []).single, contains('5/5'));
    logs[dayKey(DateTime(2027, 1, 1))]!.prayerStatus.clear();
    expect(associations(logs, now, 420, []), isEmpty);
  });

  test(
    'durable consent binds the approved profile, provider and model',
    () async {
      final s = await loadState();
      await s.storage.saveCoachMemory(profile);
      await MemoryPolicy.save(key, 'm', capture: true, profile: profile);
      Future<MemoryPolicy> read(String k, String model) =>
          MemoryPolicy.load(k, model, s.storage.loadCoachMemory);
      expect((await read(key, 'm')).profile!.value(MemoryField.name), 'Nora');
      expect((await read(key, 'other')).profile, isNull);
      expect((await read('different', 'm')).capture, isFalse);
      await s.storage.saveCoachMemory(
        profile.edit(MemoryField.name, 'Other', now),
      );
      expect((await read(key, 'm')).profile, isNull);
      await s.storage.clearAll();
      expect((await read(key, 'm')).capture, isFalse);
    },
  );

  test(
    'only successful eligible general messages auto-save after opt-in',
    () async {
      final s = await loadState();
      s.apiKey = key;
      final bodies = <String>[];
      final chat = AgUiChat(
        s,
        client: () => OpenRouterClient(
          apiKey: key,
          model: 'm',
          client: MockClient.streaming((request, body) async {
            bodies.add(await body.bytesToString());
            return sse([
              {'content': 'My name is a model'},
            ]);
          }),
        ),
      );
      addTearDown(chat.dispose);
      await chat.send('I usually walk');
      expect(await s.storage.loadEpisodes(), isEmpty);
      s.memoryPolicy = await MemoryPolicy.save(
        key,
        s.settings.model,
        capture: true,
        profile: profile,
      );
      chat.newChat();
      await chat.send(
        'Most mornings I wake up before sunrise. How can I improve?',
      );
      expect(bodies.last, contains('Nora'));
      expect(
        (await s.storage.loadEpisodes()).single.text,
        'Most mornings I wake up before sunrise',
      );
      chat.share(money: CoachMoney.totals, planner: false, otherGoals: {});
      await chat.send('I prefer cash');
      expect(await s.storage.loadEpisodes(), hasLength(1));
      chat.newChat();
      s.settings.model = 'another';
      await chat.send('I prefer bullet points');
      expect(bodies.last, isNot(contains('Nora')));
      expect(await s.storage.loadEpisodes(), hasLength(1));
      expect(extractStatements('I prefer my PIN code 1234'), isEmpty);
      expect(extractStatements('My name is Alan?'), isEmpty);
      expect(extractStatements('I keep procrastinating'), [
        'I keep procrastinating',
      ]);
    },
  );

  testWidgets('opt in from sharing sheet then revoke across chats', (
    tester,
  ) async {
    final s = await loadState();
    s.apiKey = key;
    await s.storage.saveCoachMemory(profile);
    final chat = AgUiChat(s);
    addTearDown(chat.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatScreen(state: s, chat: chat),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    for (final enable in [true, false]) {
      await tap(find.byKey(const Key('chat-context')));
      await tap(find.text('Remember profile sharing'));
      await tap(find.text('Done'));
      chat.newChat();
      await tester.pumpAndSettle();
      expect(chat.access.memory != null, enable);
      expect(chat.access.planner, isFalse);
      expect(chat.access.money, CoachMoney.none);
    }
  });
}
