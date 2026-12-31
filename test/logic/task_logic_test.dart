import 'package:adaptive_planner/Service/task_prioritization_service.dart';
import 'package:adaptive_planner/models/task.dart';
import 'package:adaptive_planner/models/subtask.dart';
import 'package:adaptive_planner/utils/task_logic.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 5, 13, 15); // a Wednesday, 3 PM

Task task({
  String title = 'Task',
  DateTime? deadline,
  bool done = false,
  String category = 'Study',
  String? description,
  TaskRepeat repeat = TaskRepeat.none,
  List<Subtask> subtasks = const [],
  TaskPriority priority = TaskPriority.medium,
  TaskEnergyLevel energy = TaskEnergyLevel.medium,
}) =>
    Task(
      id: title,
      userId: 'u1',
      title: title,
      description: description,
      deadline: deadline ?? now.add(const Duration(days: 1)),
      priority: priority,
      category: category,
      requiredEnergy: energy,
      isCompleted: done,
      repeat: repeat,
      subtasks: subtasks,
    );

void main() {
  group('completion time', () {
    test('completing a task records when it was completed', () {
      expect(task().withCompletion(true, now).completedAt, now);
    });

    test('reopening a task clears the completion time', () {
      final done = task().withCompletion(true, now);
      expect(done.withCompletion(false, now).completedAt, isNull);
    });

    test('completion time survives saving and loading', () {
      final saved = task().withCompletion(true, now).toFirestore();
      saved['completedAt'] = Timestamp.fromDate(saved['completedAt']);
      expect(Task.fromFirestore(saved, 'x').completedAt, now);
    });

    test('older tasks without a completion time load as unknown', () {
      expect(
          Task.fromFirestore({'isCompleted': true}, 'x').completedAt, isNull);
    });
  });

  group('repeating tasks', () {
    test('a task that does not repeat has no next date', () {
      expect(nextDeadline(now, TaskRepeat.none, now), isNull);
    });

    test('daily moves to the next day at the same time', () {
      expect(nextDeadline(DateTime(2026, 5, 13, 18), TaskRepeat.daily, now),
          DateTime(2026, 5, 14, 18));
    });

    test('weekdays skips the weekend', () {
      final friday = DateTime(2026, 5, 15, 9);
      expect(nextDeadline(friday, TaskRepeat.weekdays, friday),
          DateTime(2026, 5, 18, 9));
    });

    test('weekly keeps the weekday', () {
      expect(nextDeadline(DateTime(2026, 5, 13, 18), TaskRepeat.weekly, now),
          DateTime(2026, 5, 20, 18));
    });

    test('monthly uses the last day when the month is shorter', () {
      final jan31 = DateTime(2027, 1, 31, 9);
      expect(nextDeadline(jan31, TaskRepeat.monthly, jan31),
          DateTime(2027, 2, 28, 9));
    });

    test('monthly returns to the original day after a short month', () {
      final feb28 = DateTime(2027, 2, 28, 9);
      expect(nextDeadline(feb28, TaskRepeat.monthly, feb28, monthDay: 31),
          DateTime(2027, 3, 31, 9));
    });

    test('a long overdue task jumps to a future date', () {
      final next =
          nextDeadline(DateTime(2026, 4, 1, 9), TaskRepeat.daily, now)!;
      expect(next, DateTime(2026, 5, 14, 9));
    });

    test('the next occurrence starts fresh', () {
      final done = task(
        repeat: TaskRepeat.weekly,
        deadline: DateTime(2026, 5, 13, 18),
        subtasks: [
          Subtask(id: 's', title: 'Step', isCompleted: true, order: 0)
        ],
      ).withCompletion(true, now);
      final next = done.nextOccurrence(now)!;
      expect(next.id, isNull);
      expect(next.isCompleted, isFalse);
      expect(next.completedAt, isNull);
      expect(next.repeat, TaskRepeat.weekly);
      expect(next.subtasks.single.isCompleted, isFalse);
    });

    test('repeat setting survives saving and loading', () {
      final map = task(repeat: TaskRepeat.weekdays).toFirestore();
      expect(Task.fromFirestore(map, 'x').repeat, TaskRepeat.weekdays);
    });

    test('older tasks load as not repeating', () {
      expect(Task.fromFirestore({}, 'x').repeat, TaskRepeat.none);
    });
  });

  group('search', () {
    final essay = task(title: 'Write Essay', category: 'Study');
    final gym = task(
        title: 'Gym', category: 'Wellness', description: 'Leg day with Sara');
    final list = [essay, gym];

    test('matches the title in any letter case', () {
      expect(searchTasks(list, 'essay'), [essay]);
    });
    test('matches the description and category', () {
      expect(searchTasks(list, 'sara'), [gym]);
      expect(searchTasks(list, 'wellness'), [gym]);
    });
    test('needs every word to match', () {
      expect(searchTasks(list, 'gym essay'), isEmpty);
    });
    test('a blank search returns everything', () {
      expect(searchTasks(list, '  '), list);
    });
  });

  group('groups', () {
    test('tasks land in the right group', () {
      expect(groupFor(task(deadline: DateTime(2026, 5, 12, 23)), now),
          TaskGroup.overdue);
      expect(groupFor(task(deadline: DateTime(2026, 5, 13, 9)), now),
          TaskGroup.overdue);
      expect(groupFor(task(deadline: DateTime(2026, 5, 13, 23, 59)), now),
          TaskGroup.today);
      expect(groupFor(task(deadline: DateTime(2026, 5, 14)), now),
          TaskGroup.upcoming);
      expect(groupFor(task(deadline: DateTime(2026, 5, 1), done: true), now),
          TaskGroup.completed);
    });

    test('groups come in order and empty ones are left out', () {
      final groups = groupTasks([
        task(title: 'later', deadline: DateTime(2026, 5, 20)),
        task(title: 'late', deadline: DateTime(2026, 5, 10)),
      ], now);
      expect(groups.keys, [TaskGroup.overdue, TaskGroup.upcoming]);
    });
  });

  group('due label', () {
    test('counts calendar days, not blocks of 24 hours', () {
      expect(dueLabel(DateTime(2026, 5, 13, 22), now), 'Today, 10:00 PM');
      expect(dueLabel(DateTime(2026, 5, 14, 8), now), 'Tomorrow, 8:00 AM');
      expect(dueLabel(DateTime(2026, 5, 16, 8), now), 'In 3 days, May 16');
    });

    test('an overdue task shows when it was due', () {
      expect(
          dueLabel(DateTime(2026, 5, 12, 17), now), 'Overdue, May 12 5:00 PM');
    });
  });

  group('categories', () {
    test('old lowercase categories match the current names', () {
      expect(sameCategory('study', 'Study'), isTrue);
      expect(sameCategory('work', 'Study'), isFalse);
    });
    test('a saved category resolves to the listed spelling', () {
      expect(resolveCategory('personal', ['Study', 'Personal']), 'Personal');
    });
    test('an unknown category falls back to No Category when listed', () {
      expect(resolveCategory('gone', ['Study', 'No Category']), 'No Category');
    });
  });

  group('suggestion order', () {
    List<String> order(List<Task> tasks, {String? mood, String? energy}) =>
        TaskPrioritizationService.prioritizeTasks(tasks, mood, energy, null,
                now: now)
            .map((t) => t.title)
            .toList();

    test('a task due tomorrow evening is less urgent than one due tonight', () {
      expect(
          order([
            task(title: 'tomorrow', deadline: DateTime(2026, 5, 14, 14)),
            task(title: 'tonight', deadline: DateTime(2026, 5, 13, 22)),
          ]),
          ['tonight', 'tomorrow']);
    });

    test('an overdue task comes before one due today', () {
      expect(
          order([
            task(title: 'today', deadline: DateTime(2026, 5, 13, 22)),
            task(title: 'overdue', deadline: DateTime(2026, 5, 12, 17)),
          ]),
          ['overdue', 'today']);
    });

    test('equal scores are ordered by deadline', () {
      expect(
          order([
            task(title: 'second', deadline: DateTime(2026, 5, 16)),
            task(title: 'first', deadline: DateTime(2026, 5, 15)),
          ]),
          ['first', 'second']);
    });

    test('a calm mood suits high-energy work better than a stressed one', () {
      final hard = task(title: 'hard', energy: TaskEnergyLevel.high);
      final easy = task(title: 'easy', energy: TaskEnergyLevel.low);
      expect(order([easy, hard], mood: 'calm').first, 'hard');
      expect(order([hard, easy], mood: 'stressed').first, 'easy');
    });
  });
}
