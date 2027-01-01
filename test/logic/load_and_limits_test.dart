import 'dart:async';

import 'package:adaptive_planner/Service/account_service.dart';
import 'package:adaptive_planner/Service/category_service.dart';
import 'package:adaptive_planner/Service/journal_service.dart';
import 'package:adaptive_planner/Service/notification_service.dart';
import 'package:adaptive_planner/Service/open_router.dart';
import 'package:adaptive_planner/Service/task_breakdown_service.dart';
import 'package:adaptive_planner/models/journal_entry.dart';
import 'package:adaptive_planner/models/task.dart';
import 'package:adaptive_planner/utils/limits.dart';
import 'package:adaptive_planner/utils/live_value.dart';
import 'package:adaptive_planner/utils/pending_write.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('savedOrQueued', () {
    const patience = Duration(milliseconds: 20);

    test('stops waiting when there is no connection', () async {
      final neverConfirmed = Completer<void>().future;
      expect(await savedOrQueued(neverConfirmed, patience: patience), isFalse);
    });

    test('confirms a save and passes on a refusal', () async {
      expect(await savedOrQueued(Future.value(), patience: patience), isTrue);
      await expectLater(
          savedOrQueued(Future.error(Exception('denied')), patience: patience),
          throwsException);
    });
  });

  test('LiveValue reads once and gives late listeners the latest value',
      () async {
    var reads = 0;
    final source = StreamController<int>.broadcast(onListen: () => reads++);
    final live = LiveValue(source.stream);
    source.add(7);
    await pumpEventQueue();

    expect(await live.stream.first, 7);
    expect(await live.stream.first, 7);
    expect(reads, 1);

    live.dispose();
    expect(source.hasListener, isFalse);
  });

  test('deleting an account removes all of it and nothing of anyone else',
      () async {
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < 450; i++) {
      await db.collection('tasks').add({'userId': 'me'});
    }
    for (final name in ['tasks', 'journals', 'moodCheckIns', 'focusSessions']) {
      await db.collection(name).add({'userId': 'me'});
      await db.collection(name).add({'userId': 'other'});
    }
    final me = db.collection('users').doc('me');
    await me.set({'avatar': 'x'});
    await me.collection('categories').add({'name': 'Chess'});
    await me.collection('focusPrefs').doc('prefs').set({'workMinutes': 25});

    await AccountService(db: db).deleteAllData('me');

    for (final name in ['tasks', 'journals', 'moodCheckIns', 'focusSessions']) {
      final left = (await db.collection(name).get()).docs;
      expect([for (final d in left) d['userId']], ['other'], reason: name);
    }
    expect((await me.get()).exists, isFalse);
    expect((await me.collection('categories').get()).docs, isEmpty);
    expect((await me.collection('focusPrefs').get()).docs, isEmpty);
  });

  group('limits', () {
    final auth =
        MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me'));

    test('a journal entry that is too long is refused, not cut', () async {
      final db = FakeFirebaseFirestore();
      final service = JournalService(db: db, auth: auth);
      await expectLater(service.addJournalEntry('x' * (maxJournalLength + 1)),
          throwsA(isA<InputProblem>()));
      expect((await db.collection('journals').get()).docs, isEmpty);
    });

    test('a category name that is too long is refused', () async {
      final service = CategoryService(db: FakeFirebaseFirestore(), auth: auth);
      await expectLater(service.addCategory('x' * (maxCategoryNameLength + 1)),
          throwsA(isA<InputProblem>()));
    });

    test('only part of a very long text is sent to the AI', () {
      expect(shortenForAi('short'), 'short');
      expect(shortenForAi('x' * 20000), hasLength(maxAiTextLength));
    });
  });

  test('splitting a task falls back when the AI does not answer', () async {
    final steps = await TaskBreakdownService.breakdownTask(
      'Research essay',
      null,
      TaskPriority.high,
      DateTime(2027),
      ai: OpenRouter(
        apiKey: 'k',
        timeout: const Duration(milliseconds: 20),
        client: MockClient((_) => Completer<http.Response>().future),
      ),
    );
    expect(steps, hasLength(5));
  });

  test('switching notifications off stops every reminder', () {
    expect(NotificationPreference().reminders, hasLength(4));
    expect(
        NotificationPreference(enableNotifications: false).reminders, isEmpty);
    expect(
        NotificationPreference(enableMoodCheck: false)
            .reminders
            .map((r) => r.id),
        [1, 3, 4]);
  });

  test('an edited entry shows its new text', () {
    final entry = JournalEntry(
            id: 'j', userId: 'me', text: 'old', date: DateTime(2026), mood: 'x')
        .withText('I feel tired', null);
    expect(entry.text, 'I feel tired');
    expect(entry.mood, 'Negative');
    expect(entry.actionableSteps, hasLength(3));
  });
}
