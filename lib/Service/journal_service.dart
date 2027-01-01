import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/journal_entry.dart';
import '../utils/limits.dart';
import '../utils/pending_write.dart';
import 'ai_service.dart';

/// Saves journal entries and adds feedback to them.
class JournalService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final AiService _aiService;

  JournalService({FirebaseFirestore? db, FirebaseAuth? auth, AiService? ai})
      : _firestore = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _aiService = ai ?? AiService();

  CollectionReference<Map<String, dynamic>> get _journals =>
      _firestore.collection('journals');

  /// The user's entries, newest first.
  Stream<List<JournalEntry>> getJournalEntries() {
    final user = _auth.currentUser;
    if (user == null) return Stream.value([]);
    return _journals
        .where('userId', isEqualTo: user.uid)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snapshot) => [
              for (final doc in snapshot.docs)
                JournalEntry.fromMap(doc.data(), doc.id).withSteps(),
            ]);
  }

  /// Saves a new entry, then adds its feedback. Returns false when the entry
  /// is saved on the device but not sent yet.
  Future<bool> addJournalEntry(String text) async {
    final user = _auth.currentUser;
    if (user == null) throw const InputProblem('Please log in again to save.');
    _checkLength(text);

    final doc = _journals.doc();
    final sent = await savedOrQueued(doc.set(
        JournalEntry(userId: user.uid, text: text, date: DateTime.now())
            .toMap()));
    await _addFeedback(doc, text);
    return sent;
  }

  /// Saves the new text, then replaces the feedback. Returns the feedback, and
  /// whether the text was sent, as in [addJournalEntry].
  Future<({bool sent, Map<String, dynamic>? feedback})> updateJournalEntry(
      String entryId, String newText) async {
    _checkLength(newText);
    final doc = _journals.doc(entryId);
    final sent = await savedOrQueued(doc.update({
      'text': newText,
      'mood': null,
      'aiFeedback': null,
      'actionableSteps': null,
    }));
    return (sent: sent, feedback: await _addFeedback(doc, newText));
  }

  Future<bool> deleteJournalEntry(String entryId) =>
      savedOrQueued(_journals.doc(entryId).delete());

  void _checkLength(String text) {
    if (text.length > maxJournalLength) {
      throw InputProblem('This entry is ${text.length - maxJournalLength} '
          'characters too long. Please split it in two.');
    }
  }

  /// Adds mood, feedback and steps to an entry that is already saved. A
  /// failure here is not passed on: the text is safe, and an entry without
  /// steps gets them when it is read.
  Future<Map<String, dynamic>?> _addFeedback(
      DocumentReference<Map<String, dynamic>> doc, String text) async {
    try {
      final result = await _aiService.analyzeJournalEntry(text);
      // The answer can take a while. Meanwhile the entry may have been edited
      // again or deleted, and then this answer is out of date.
      final stored = (await doc.get()).data();
      if (stored?['text'] != text) return null;
      final feedback = {
        'mood': result['mood'],
        'aiFeedback': result['feedback'],
        'actionableSteps': result['actionableSteps'],
      };
      await savedOrQueued(doc.update(feedback));
      return feedback;
    } catch (e) {
      debugPrint('Journal feedback not added: $e');
      return null;
    }
  }
}
