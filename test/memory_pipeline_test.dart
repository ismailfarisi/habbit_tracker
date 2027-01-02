import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/agent/coach_memory.dart';
import 'package:habit_tracker/agent/conversation_search.dart';
import 'package:habit_tracker/agent/episode.dart';
import 'package:habit_tracker/agent/memory_insights.dart';
import 'package:habit_tracker/agent/recorded_patterns.dart';
import 'package:habit_tracker/agent/semantic_query.dart';
import 'package:habit_tracker/models.dart';
import 'package:habit_tracker/services/openrouter.dart';
import 'package:habit_tracker/widgets/coach_memory_editor.dart';
import 'package:http/testing.dart';

import 'support.dart';

RecallSource source(List<String> messages) => (
  threadId: 'history',
  updated: DateTime(2026, 1, 1),
  messages: [
    for (final m in messages) {'role': 'user', 'content': m},
    {'role': 'assistant', 'content': 'My name is Hal'},
    {'role': 'tool', 'content': 'My name is API'},
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    mockPlugins();
    FlutterSecureStorage.setMockInitialValues({});
  });
  const empty = CoachMemory.empty();
  test(
    'only first-person evidence, duplicate consolidation and alternate values',
    () {
      final rows = suggestions([
        source([
          'My name is Noor.',
          'CALL ME noor',
          'My name is Lin',
          'My name is Ada?',
          'I prefer short replies.',
          'I want to share my password',
          'Call me tomorrow',
          'I struggle with sleep',
          'I struggle with sleep.',
          'هدفي تعلم العربية',
        ]),
      ], empty);
      expect(rows.where((p) => p.field == MemoryField.name), hasLength(2));
      expect(rows.first.mentions, 2);
      expect(
        rows.where((p) => p.field == MemoryField.routine).single.mentions,
        2,
      );
      expect(
        rows.where((p) => p.field == MemoryField.priority).single.value,
        'تعلم العربية',
      );
      expect(
        rows.where((p) => p.field == MemoryField.style).single.value,
        'short replies',
      );
      expect(empty.encode(), isNull);
      expect(
        suggestions([
          source(['Call me Noor']),
        ], empty.edit(MemoryField.name, 'Noor', DateTime.now())),
        isEmpty,
      );
    },
  );

  testWidgets(
    'a conflicting suggestion cannot change the profile until saved',
    (tester) async {
      final original = empty.edit(MemoryField.name, 'Noor', DateTime.now());
      CoachMemory? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: CoachMemoryEditor(
            memory: original,
            proposals: suggestions([
              source(['Call me Lina']),
            ], original),
            save: (v) async {
              saved = v;
            },
          ),
        ),
      );
      Future<void> tap(String label) async {
        final f = find.text(label);
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap('Suggestions from your messages');
      await tap('Lina');
      expect(find.text('Replace the current value?'), findsOneWidget);
      await tap('Replace in form');
      expect(original.value(MemoryField.name), 'Noor');
      expect(saved, isNull);
      await tap('Save on device');
      expect(saved!.value(MemoryField.name), 'Lina');
    },
  );

  test(
    'saved episodes survive rotation, omitted from export, reset clears them',
    () async {
      final s = await loadState();
      final old = DateTime(2025, 2, 3);
      await s.storage.saveEpisodes([
        Episode('My saved trip', old, DateTime(2025, 8)),
      ]);
      final copy = (await s.storage.loadEpisodes()).single;
      expect(copy.updated, old);
      expect(copy.text, 'My saved trip');
      expect(
        s.storage.exportJson(includeChat: true),
        isNot(contains('My saved trip')),
      );
      await s.storage.clearAll();
      expect(await s.storage.loadEpisodes(), isEmpty);
      expect(
        () => Episode.encode(List.filled(Episode.limit + 1, copy)),
        throwsFormatException,
      );
    },
  );

  test(
    'domain paraphrases, cross-language concepts and no-match abstention',
    () {
      final rows = [
        source(['After Fajr I read Quran', 'I went to the gym', 'I am early']),
      ];
      expect(searchConversations(rows, 'dawn prayer').single.index, 0);
      expect(searchConversations(rows, 'صلاة الفجر').single.index, 0);
      expect(searchConversations(rows, 'workout').single.index, 1);
      expect(searchConversations(rows, 'workout injury'), isEmpty);
      expect(searchConversations(rows, 'unknown'), isEmpty);
    },
  );

  test(
    'expansion sends just the query and returns bounded alternatives',
    () async {
      late List messages;
      final mock = MockClient.streaming((request, body) async {
        messages = jsonDecode(await body.bytesToString())['messages'];
        return sse([
          {'content': '["commute","commute",null]'},
        ]);
      });
      final terms = await expandQuery(
        OpenRouterClient(
          apiKey: 'sk-or-v1-synthetic-test-key-0001',
          model: 'test',
          client: mock,
        ),
        'journey to work',
      );
      expect(messages, hasLength(2));
      expect(messages.last['content'], 'journey to work');
      expect(terms, ['commute']);
      final history = [
        source(['My commute took two hours']),
      ];
      expect(
        searchConversations(
          history,
          'journey to work',
          expansions: terms,
        ).single.index,
        0,
      );
      expect(jsonEncode(messages), isNot(contains('two hours')));
    },
  );

  test('paired samples, missing records and corrections', () {
    final days = List.generate(
      10,
      (i) => DayLog(
        wakeAt: DateTime(2026, 12, i + 1, i < 5 ? 4 : 7),
        prayers: {'Fajr'},
        prayerStatus: {'Fajr': i < 5 ? prayerOnTime : prayerLate},
      ),
    );
    expect(recordedPatterns(days.take(3).toList(), 300), isEmpty);
    final result = recordedPatterns([...days, DayLog()], 300);
    expect(result.any((s) => s.contains('5/5') && s.contains('0/5')), isTrue);
    expect(result.any((s) => s.contains('5 of 10 logged mornings')), isTrue);
    for (final d in days) {
      d.prayerStatus.clear();
    }
    expect(recordedPatterns(days, 300).any((s) => s.contains('Fajr')), isFalse);
  });
}
