import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_tracker/agent/conversation_search.dart';
import 'package:habit_tracker/screens/chat_screen.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(mockPlugins);

  test('phrase before recency, all keywords, Arabic and role filtering', () {
    final sources = [
      (
        threadId: 'a',
        updated: DateTime(2026),
        messages: <Map<String, dynamic>>[
          {'role': 'user', 'content': 'Try before Fajr'},
          {'role': 'user', 'content': 'أذكار الفَجْر'},
          {'role': 'assistant', 'content': 'before fajr'},
          {'role': 'tool', 'content': 'before fajr'},
          {'role': 'user', 'content': null},
        ],
      ),
      (
        threadId: 'b',
        updated: DateTime(2027),
        messages: <Map<String, dynamic>>[
          {'role': 'user', 'content': 'Before the Fajr prayer'},
          {'role': 'user', 'content': 'Before the Fajr prayer'},
          {'role': 'user', 'content': 'Before noon'},
        ],
      ),
    ];
    expect(
      searchConversations(sources, '  BEFORE  fajr ').map((r) => r.threadId),
      ['a', 'b'],
    );
    expect(searchConversations(sources, 'اذكار الفجر').single.index, 1);
    expect(searchConversations(sources, ' '), isEmpty);
    expect(searchConversations(sources, 'fajr noon'), isEmpty);
  });

  testWidgets('recall only stages a reviewed quote, preserving the draft', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final chat = AgUiChat(await loadState());
    addTearDown(chat.dispose);
    chat.setDraft('Help me plan');
    final id = chat.threadId;
    chat.threads.add(
      ChatThread('source', 'Study', DateTime(2026), [
        {'role': 'user', 'content': 'Read after Fajr'},
      ], draft: 'unsent secret'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ChatHistoryScreen(chat: chat),
                ),
              ),
              child: const Text('History'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('History');
    Future<void> search(String query) async {
      await tester.enterText(find.byType(EditableText), query);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await search('secret');
    expect(find.text('No matching messages from you.'), findsOneWidget);
    await search('fajr');
    await tap('Read after Fajr');
    await tap('Cancel');
    expect(chat.draft, 'Help me plan');
    await tap('Read after Fajr');
    await tap('Save for later');
    expect(await chat.state.storage.loadEpisodes(), hasLength(1));
    await tap('Read after Fajr');
    await tap('Add to draft');
    expect(chat.threadId, id);
    expect(chat.history, isEmpty);
    expect(chat.draft, startsWith('Help me plan'));
    expect(chat.draft, contains('"Read after Fajr"'));
    expect(chat.access.memory, isNull);
    chat.deleteThread('source');
    await tap('History');
    await search('fajr');
    await tap('Read after Fajr');
    await tap('Forget saved copy');
    expect(await chat.state.storage.loadEpisodes(), isEmpty);
    expect(find.text('No matching messages from you.'), findsOneWidget);
  });
}
