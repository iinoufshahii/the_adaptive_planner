/// Pure task rules shared by the screens and services: grouping, search,
/// category matching and repeat dates. No Flutter or Firebase calls here, so
/// everything can be tested with a fixed clock.
library;

import 'package:intl/intl.dart';

import '../models/task.dart';

/// Sections of the task list, in display order.
enum TaskGroup { overdue, today, upcoming, completed }

extension TaskGroupLabel on TaskGroup {
  String get label => switch (this) {
        TaskGroup.overdue => 'Overdue',
        TaskGroup.today => 'Today',
        TaskGroup.upcoming => 'Upcoming',
        TaskGroup.completed => 'Completed',
      };
}

extension TaskRepeatLabel on TaskRepeat {
  String get label => switch (this) {
        TaskRepeat.none => 'Does not repeat',
        TaskRepeat.daily => 'Every day',
        TaskRepeat.weekdays => 'Every weekday',
        TaskRepeat.weekly => 'Every week',
        TaskRepeat.monthly => 'Every month',
      };
}

/// The one section [task] belongs to. A task whose time has already passed
/// today is overdue, not "today", so it is never counted twice.
TaskGroup groupFor(Task task, DateTime now) {
  if (task.isCompleted) return TaskGroup.completed;
  if (task.deadline.isBefore(now)) return TaskGroup.overdue;
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return task.deadline.isBefore(tomorrow)
      ? TaskGroup.today
      : TaskGroup.upcoming;
}

/// Splits [tasks] into sections, keeping their order and skipping empty ones.
Map<TaskGroup, List<Task>> groupTasks(List<Task> tasks, DateTime now) {
  final groups = {for (final g in TaskGroup.values) g: <Task>[]};
  for (final task in tasks) {
    groups[groupFor(task, now)]!.add(task);
  }
  groups.removeWhere((_, list) => list.isEmpty);
  return groups;
}

/// Tasks whose title, description or category contain every word of [query].
List<Task> searchTasks(List<Task> tasks, String query) {
  final words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return tasks;
  return tasks.where((t) {
    final text =
        '${t.title} ${t.description ?? ''} ${t.category}'.toLowerCase();
    return words.every(text.contains);
  }).toList();
}

/// Categories were once saved in lowercase, so compare without letter case.
bool sameCategory(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// The spelling of [saved] used in [available], or a safe fallback when that
/// category no longer exists.
String resolveCategory(String saved, List<String> available) {
  for (final name in available) {
    if (sameCategory(name, saved)) return name;
  }
  if (available.contains('No Category')) return 'No Category';
  return available.isEmpty ? saved : available.first;
}

/// The next date after both [deadline] and [now] for a repeating task, at the
/// same time of day. Null when the task does not repeat.
///
/// [monthDay] is the day a monthly task was first set for, so one due on the
/// 31st returns to the 31st after a shorter month.
DateTime? nextDeadline(DateTime deadline, TaskRepeat repeat, DateTime now,
    {int? monthDay}) {
  if (repeat == TaskRepeat.none) return null;
  DateTime day(int offset) => DateTime(deadline.year, deadline.month,
      deadline.day + offset, deadline.hour, deadline.minute);
  DateTime month(int offset) {
    final wanted = monthDay ?? deadline.day;
    final lastDay = DateTime(deadline.year, deadline.month + offset + 1, 0).day;
    return DateTime(deadline.year, deadline.month + offset,
        wanted < lastDay ? wanted : lastDay, deadline.hour, deadline.minute);
  }

  for (var step = 1;; step++) {
    final next = switch (repeat) {
      TaskRepeat.weekly => day(step * 7),
      TaskRepeat.monthly => month(step),
      _ => day(step),
    };
    final skipped =
        repeat == TaskRepeat.weekdays && next.weekday > DateTime.friday;
    if (next.isAfter(now) && next.isAfter(deadline) && !skipped) return next;
  }
}

/// Whole calendar days from [now] to [date]. UTC keeps clock changes out of
/// the sum, and 8 AM tomorrow is one day away even late in the evening.
int calendarDaysUntil(DateTime date, DateTime now) =>
    DateTime.utc(date.year, date.month, date.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;

/// Short text for when a task is due.
String dueLabel(DateTime deadline, DateTime now) {
  final time = DateFormat('h:mm a').format(deadline);
  final day = DateFormat('MMM d').format(deadline);
  if (deadline.isBefore(now)) return 'Overdue, $day $time';
  return switch (calendarDaysUntil(deadline, now)) {
    0 => 'Today, $time',
    1 => 'Tomorrow, $time',
    final days => 'In $days days, $day',
  };
}
