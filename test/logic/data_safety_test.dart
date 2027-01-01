import 'dart:async';

import 'package:adaptive_planner/Service/ai_service.dart';
import 'package:adaptive_planner/Service/focus_service.dart';
import 'package:adaptive_planner/Service/focus_timer_manager.dart';
import 'package:adaptive_planner/Service/journal_service.dart';
import 'package:adaptive_planner/Service/task_service.dart';
import 'package:adaptive_planner/models/focus_session.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers only when the test says so, one answer per call.
class _SlowAi extends AiService {
  final answers = <String, Completer<Map<String, dynamic>>>{};

  @override
  Future<Map<String, dynamic>> analyzeJournalEntry(String text) =>
      (answers[text] = Completer()).future;

  void answer(String text, String mood) => answers[text]!.complete({
        'mood': mood,
        'feedback': 'About: $text',
        'actionableSteps': ['a', 'b', 'c'],
      });
}

class _BrokenFocusService extends FocusService {
  _BrokenFocusService() : super(db: FakeFirebaseFirestore());

  @override
  Stream<UserFocusPrefs> focusPrefsStream(String userId) =>
      Stream.error(Exception('no connection'));
}

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;

  setUp(() {
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me'));
  });

  group('subtasks', () {
    late TaskService service;

    setUp(() async {
      service = TaskService(db: db, auth: auth);
      await db.collection('tasks').doc('t').set({
        'userId': 'me',
        'title': 'Essay',
        'subtasks': [
          for (final id in ['1', '2'])
            {'id': id, 'title': 'Step $id', 'isCompleted': false, 'order': 0},
        ],
      });
    });

    Future<List> saved() async =>
        (await db.collection('tasks').doc('t').get()).data()!['subtasks'];

    test('two quick ticks are both kept', () async {
      await Future.wait([
        service.setSubtaskDone('t', '1', true),
        service.setSubtaskDone('t', '2', true),
      ]);
      expect([for (final s in await saved()) s['isCompleted']], [true, true]);
    });

    test('a step deleted while another is ticked stays deleted', () async {
      await Future.wait([
        service.deleteSubtask('t', '1'),
        service.setSubtaskDone('t', '2', true),
      ]);
      expect([for (final s in await saved()) s['id']], ['2']);
    });

    test('ticking a repeating task twice adds one next task', () async {
      await db.collection('tasks').doc('t').update({
        'repeat': 'daily',
        'deadline': DateTime.now(),
        'isCompleted': false,
      });
      final task = (await service.getTaskById('t').first)!;
      await Future.wait([
        service.setCompleted(task, true),
        service.setCompleted(task, true),
      ]);
      expect((await db.collection('tasks').get()).docs, hasLength(2));
    });

    test('a change that fails is reported', () async {
      await expectLater(
          service.setSubtaskDone('gone', '1', true), throwsException);
    });
  });

  group('journal', () {
    late _SlowAi ai;
    late JournalService service;

    setUp(() {
      ai = _SlowAi();
      service = JournalService(db: db, auth: auth, ai: ai);
    });

    Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

    test('a late answer about old text does not replace the new one', () async {
      await db.collection('journals').doc('j').set({'text': 'first'});
      final older = service.updateJournalEntry('j', 'older');
      await settle();
      final newer = service.updateJournalEntry('j', 'newer');
      await settle();
      ai.answer('newer', 'Positive');
      await newer;
      ai.answer('older', 'Negative');
      await older;

      final entry = (await db.collection('journals').doc('j').get()).data()!;
      expect(entry['text'], 'newer');
      expect(entry['mood'], 'Positive');
    });

    test('an entry deleted during its analysis is not reported as unsaved',
        () async {
      final saving = service.addJournalEntry('Short day');
      await settle();
      final entries = await db.collection('journals').get();
      await entries.docs.single.reference.delete();
      ai.answer('Short day', 'Neutral');

      await saving; // must not throw
      expect((await db.collection('journals').get()).docs, isEmpty);
    });
  });

  test('the timer survives preferences that cannot be loaded', () async {
    final timer = FocusTimerManager.forTest(
        service: _BrokenFocusService(), auth: auth, now: DateTime.now);
    await timer.loadPrefs(); // must not throw: the app start waits for this
    expect(timer.prefs, isNull);
    timer.dispose();
  });
}
