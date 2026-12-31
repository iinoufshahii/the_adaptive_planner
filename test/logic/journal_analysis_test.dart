import 'dart:convert';

import 'package:adaptive_planner/Service/ai_service.dart';
import 'package:adaptive_planner/Service/journal_service.dart';
import 'package:adaptive_planner/models/journal_entry.dart';
import 'package:adaptive_planner/utils/journal_reflection.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('on-device reflection', () {
    test('always gives three different steps and some feedback', () {
      for (final text in [
        '',
        'ok',
        'Felt tired after class but finished the readings.',
        'So stressed and overwhelmed about my exam and I slept badly, argued '
            'with a friend, skipped the gym and kept procrastinating.',
      ]) {
        final result = reflectOnJournal(text);
        final steps = result['actionableSteps'] as List<String>;
        expect(steps.toSet(), hasLength(3), reason: text);
        expect(result['feedback'], isNotEmpty);
      }
    });

    test('finds the mood', () {
      String mood(String text) => reflectOnJournal(text)['mood'] as String;
      expect(mood('I feel happy and proud today'), 'Positive');
      expect(mood('I am stressed and sad'), 'Negative');
      expect(mood('Felt tired but proud of my work'), 'Mixed');
      expect(mood('Went to the shop.'), 'Neutral');
      expect(mood("I'm not happy"), 'Negative');
      expect(mood('I was not stressed'), 'Positive');
    });

    test('steps follow what the entry is about', () {
      List<String> steps(String text) =>
          reflectOnJournal(text)['actionableSteps'] as List<String>;
      expect(steps('I barely slept, so tired').join(), contains('bed'));
      expect(steps('My exam is next week').join(), contains('study'));
      expect(steps('I barely slept, so tired'),
          isNot(steps('My exam is next week')));
    });

    test('matches whole words only', () {
      // "badminton" holds "bad", "contest" holds "test"
      expect(
          reflectOnJournal('Played badminton in a contest')['mood'], 'Neutral');
    });

    test('an entry about self-harm is pointed to real help', () {
      for (final text in ['I want to die', "I'm thinking about suicide"]) {
        final result = reflectOnJournal(text);
        expect(result['mood'], 'Negative');
        expect(
            (result['actionableSteps'] as List).join(), contains('emergency'));
      }
    });
  });

  group('AiService', () {
    http.Response reply(String content) => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': content}
            }
          ]
        }),
        200);
    const good = '{"mood":"Mixed","feedback":"From the AI",'
        '"actionableSteps":["a","b","c","d"]}';

    test('without a key the steps are made on the device', () async {
      final ai = AiService(
        apiKey: '',
        client: MockClient((_) => fail('journal text must not be sent')),
      );
      final result = await ai.analyzeJournalEntry('I feel tired');
      expect(result['actionableSteps'], hasLength(3));
      expect(result['mood'], 'Negative');
    });

    test('with a key the AI answer is used, up to three steps', () async {
      for (final content in [good, '```json\n$good\n```']) {
        final ai = AiService(
            apiKey: 'k', client: MockClient((_) async => reply(content)));
        final result = await ai.analyzeJournalEntry('hello');
        expect(result['feedback'], 'From the AI');
        expect(result['actionableSteps'], ['a', 'b', 'c']);
      }
    });

    test('a failed or unusable AI answer still gives three steps', () async {
      for (final response in [
        http.Response('no credit', 402),
        reply('Sorry, here is some text'),
        reply('{"mood":"Mixed","feedback":"x","actionableSteps":[]}'),
      ]) {
        final ai =
            AiService(apiKey: 'k', client: MockClient((_) async => response));
        final result = await ai.analyzeJournalEntry('I feel tired');
        expect(result['mood'], 'Negative');
        expect(result['actionableSteps'], hasLength(3));
      }
    });
  });

  group('JournalService', () {
    late FakeFirebaseFirestore db;
    late JournalService service;
    setUp(() {
      db = FakeFirebaseFirestore();
      service = JournalService(
        db: db,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
        ai: AiService(apiKey: ''),
      );
    });

    test('a new entry is saved with three steps', () async {
      await service.addJournalEntry('I feel tired');
      final entry = (await service.getJournalEntries().first).single;
      expect(entry.hasMood, isTrue);
      expect(entry.actionableSteps, hasLength(3));
    });

    test('older entries whose analysis failed get steps too', () async {
      await db.collection('journals').add(JournalEntry(
            userId: 'u1',
            text: 'I feel tired',
            date: DateTime.now().subtract(const Duration(days: 1)),
            mood: 'Error',
            aiFeedback: 'AI analysis is not set up in this version of the app.',
            actionableSteps: [],
          ).toMap());
      final entry = (await service.getJournalEntries().first).single;
      expect(entry.actionableSteps, hasLength(3));
      expect(entry.mood, 'Negative');
      expect(entry.aiFeedback, isNot(contains('not set up')));
    });

    test('a mood already on an entry is kept', () async {
      await db.collection('journals').add(JournalEntry(
            userId: 'u1',
            text: 'I feel tired',
            date: DateTime.now().subtract(const Duration(days: 1)),
            mood: 'calm',
          ).toMap());
      final entry = (await service.getJournalEntries().first).single;
      expect(entry.mood, 'calm');
      expect(entry.actionableSteps, hasLength(3));
    });
  });
}
