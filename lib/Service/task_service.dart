import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/subtask.dart';
import '../models/task.dart';
import '../utils/limits.dart';
import '../utils/pending_write.dart';
import 'task_prioritization_service.dart';

/// Provides task data access and management through Firestore.
///
/// Handles creating, changing, deleting and reading tasks, and ordering them
/// by the user's mood and energy. All tasks are scoped to the current authenticated user.
class TaskService {
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  TaskService({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  /// Retrieves all tasks for the current user as a stream.
  ///
  /// Returns an empty stream if no user is authenticated.
  /// Tasks are ordered by deadline (earliest first).
  Stream<List<Task>> getTasks() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Stream.empty();
    }
    return _tasks
        .where('userId', isEqualTo: uid)
        .orderBy('deadline')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Task.fromFirestore(doc.data(), doc.id))
            .toList());
  }

  /// Orders [tasks] by what suits the current mood and energy.
  static List<Task> prioritize(
          List<Task> tasks, String? mood, String? energyLevel) =>
      TaskPrioritizationService.prioritizeTasks(
        tasks,
        mood,
        energyLevel,
        (mood != null || energyLevel != null) ? DateTime.now() : null,
      );

  CollectionReference<Map<String, dynamic>> get _tasks =>
      _db.collection('tasks');

  /// The last change started for each task, see [_change].
  final _changes = <String, Future<void>>{};

  /// Changes a task based on what is stored now, not on what a screen showed.
  /// Changes to one task wait for each other, so quick taps don't undo one
  /// another. This also works offline, which a transaction does not.
  Future<bool> _change(
    String taskId,
    void Function(WriteBatch batch, DocumentReference<Map<String, dynamic>> ref,
            Map<String, dynamic> stored)
        change,
  ) async {
    late final Future<void> write;
    final started = (_changes[taskId] ?? Future<void>.value()).then((_) async {
      final ref = _tasks.doc(taskId);
      final stored = (await ref.get()).data();
      if (stored == null) {
        throw const InputProblem('This task no longer exists.');
      }
      final batch = _db.batch();
      change(batch, ref, stored);
      write = batch.commit();
    });
    // The next change waits for this one, but not long when offline, and goes
    // ahead even if this one could not be made.
    final turn = started
        .then((_) => savedOrQueued(write, patience: const Duration(seconds: 1)))
        .then((_) {}, onError: (_) {});
    _changes[taskId] = turn;
    try {
      await started;
      return await savedOrQueued(write);
    } finally {
      if (identical(_changes[taskId], turn)) _changes.remove(taskId);
    }
  }

  Future<bool> _changeSubtasks(
          String taskId, List<Subtask> Function(List<Subtask> subtasks) edit) =>
      _change(taskId, (batch, ref, stored) {
        final subtasks = edit([
          for (final s in stored['subtasks'] as List<dynamic>? ?? const [])
            Subtask.fromMap(Map<String, dynamic>.from(s as Map)),
        ]);
        if (subtasks.length > maxSubtasks) {
          throw const InputProblem(
              'A task can have up to $maxSubtasks subtasks.');
        }
        batch.update(ref, {
          'subtasks': [for (final s in subtasks) s.toMap()],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  // The methods below return false when the change is saved on the device but
  // not sent yet.

  Future<bool> addTask(Task task) =>
      savedOrQueued(_tasks.add(task.toFirestore(forCreate: true)));

  /// Saves only what the edit form shows. Subtasks and completion may have
  /// changed since the form was opened, so they are left alone.
  Future<bool> updateTaskDetails(Task task) {
    final data = task.toFirestore()
      ..remove('userId')
      ..remove('subtasks')
      ..remove('isCompleted')
      ..remove('completedAt')
      ..remove('nextTaskId');
    return savedOrQueued(_tasks.doc(task.id).update(data));
  }

  /// Ticks [task] off or reopens it. Completing a repeating task also adds its
  /// next occurrence, once: reopening and completing it again adds no copy.
  Future<bool> setCompleted(Task task, bool done) =>
      _change(task.id!, (batch, ref, stored) {
        final now = DateTime.now();
        final current = Task.fromFirestore(stored, ref.id);
        var nextTaskId = current.nextTaskId;
        if (done && !current.isCompleted && nextTaskId == null) {
          final next = current.nextOccurrence(now);
          if (next != null) {
            final nextRef = _tasks.doc();
            batch.set(nextRef, next.toFirestore(forCreate: true));
            nextTaskId = nextRef.id;
          }
        }
        batch.update(ref, {
          'isCompleted': done,
          'completedAt': done ? Timestamp.fromDate(now) : null,
          'nextTaskId': nextTaskId,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });

  /// Adds a subtask for each title, after the ones already there.
  Future<bool> addSubtasks(String taskId, List<String> titles) {
    final id = DateTime.now().millisecondsSinceEpoch;
    return _changeSubtasks(
      taskId,
      (subtasks) => [
        ...subtasks,
        for (final (i, title) in titles.indexed)
          Subtask(id: '$id$i', title: title, order: subtasks.length + i),
      ],
    );
  }

  Future<bool> setSubtaskDone(String taskId, String subtaskId, bool done) =>
      _changeSubtasks(
        taskId,
        (subtasks) => [
          for (final s in subtasks)
            s.id == subtaskId ? s.copyWith(isCompleted: done) : s,
        ],
      );

  Future<bool> deleteSubtask(String taskId, String subtaskId) =>
      _changeSubtasks(taskId,
          (subtasks) => subtasks..removeWhere((s) => s.id == subtaskId));

  /// Removes every subtask from a task.
  Future<bool> clearSubtasks(String taskId) =>
      _changeSubtasks(taskId, (_) => []);

  Future<bool> deleteTask(String taskId) =>
      savedOrQueued(_tasks.doc(taskId).delete());

  /// Get a single task by ID as a stream for real-time updates
  Stream<Task?> getTaskById(String taskId) {
    return _tasks.doc(taskId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Task.fromFirestore(doc.data()!, doc.id);
    });
  }
}
