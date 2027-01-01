import 'package:cloud_firestore/cloud_firestore.dart';

/// Removes everything the app keeps about one person.
class AccountService {
  AccountService({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Firestore allows 500 changes in one batch
  static const _batchSize = 400;

  static const _collections = [
    'tasks',
    'journals',
    'moodCheckIns',
    'focusSessions',
  ];
  static const _profileCollections = ['categories', 'focusPrefs'];

  /// Deletes all of [userId]'s data. Safe to run again if it was interrupted.
  Future<void> deleteAllData(String userId) async {
    final profile = _db.collection('users').doc(userId);
    for (final name in _collections) {
      await _deleteAll(_db.collection(name).where('userId', isEqualTo: userId));
    }
    for (final name in _profileCollections) {
      await _deleteAll(profile.collection(name));
    }
    await profile.delete();
  }

  Future<void> _deleteAll(Query<Map<String, dynamic>> query) async {
    while (true) {
      final found = await query.limit(_batchSize).get();
      if (found.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in found.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }
}
