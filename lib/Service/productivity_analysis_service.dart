import '../models/focus_session.dart';

/// The day or part of the day in which someone gets the most done.
class WorkPeak {
  /// For example "Tuesday" or "Morning"
  final String label;

  /// The hours [label] stands for, for a part of the day
  final String? hours;
  final int tasks;
  final int focusMinutes;

  const WorkPeak({
    required this.label,
    this.hours,
    this.tasks = 0,
    this.focusMinutes = 0,
  });

  /// The work behind the answer, for example "5 tasks · 2h 5m focus"
  String get summary {
    final h = focusMinutes ~/ 60;
    final m = focusMinutes % 60;
    return [
      if (tasks > 0) '$tasks ${tasks == 1 ? 'task' : 'tasks'}',
      if (focusMinutes > 0)
        '${[if (h > 0) '${h}h', if (m > 0) '${m}m'].join(' ')} focus',
    ].join(' · ');
  }
}

/// Best day and time to work. Both are null until there is enough work to
/// tell.
class ProductivityResult {
  final WorkPeak? bestDay;
  final WorkPeak? bestTime;

  const ProductivityResult({this.bestDay, this.bestTime});
}

/// Finds when someone gets the most done, from when they tick off tasks and
/// run focus sessions.
class ProductivityAnalysisService {
  /// Older work is left out, so the answer follows a change of routine.
  static const historyDays = 90;

  /// Fewer finished tasks and sessions than this say nothing about a habit.
  static const minimumRecords = 3;

  /// Focus time that counts as much as one finished task
  static const _minutesPerTask = 25;

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Parts of the day, each running from its hour to the next one's
  static const _parts = [
    (from: 0, label: 'Late Night', hours: '12–5 am'),
    (from: 5, label: 'Early Morning', hours: '5–8 am'),
    (from: 8, label: 'Morning', hours: '8–11 am'),
    (from: 11, label: 'Midday', hours: '11 am–2 pm'),
    (from: 14, label: 'Afternoon', hours: '2–5 pm'),
    (from: 17, label: 'Evening', hours: '5–9 pm'),
    (from: 21, label: 'Night', hours: '9 pm–12 am'),
  ];

  /// The start of the history [analyze] looks at
  static DateTime historyStart(DateTime now) =>
      DateTime(now.year, now.month, now.day - historyDays);

  ProductivityResult analyze({
    List<DateTime> completedAt = const [],
    List<FocusSession> sessions = const [],
    DateTime? now,
  }) {
    final since = historyStart(now ?? DateTime.now());
    final work = [
      for (final at in completedAt) (at: at, tasks: 1, minutes: 0),
      for (final s in sessions)
        if (s.durationMinutes > 0)
          (at: s.start, tasks: 0, minutes: s.durationMinutes),
    ].where((w) => !w.at.isBefore(since)).toList();
    if (work.length < minimumRecords) return const ProductivityResult();

    final days = List.generate(_days.length, (_) => _Total());
    final parts = List.generate(_parts.length, (_) => _Total());
    for (final w in work) {
      days[w.at.weekday - 1].add(w.at, w.tasks, w.minutes);
      parts[_parts.lastIndexWhere((p) => p.from <= w.at.hour)]
          .add(w.at, w.tasks, w.minutes);
    }

    final day = _best(days);
    final part = _best(parts);
    return ProductivityResult(
      bestDay: WorkPeak(
        label: _days[day],
        tasks: days[day].tasks,
        focusMinutes: days[day].minutes,
      ),
      bestTime: WorkPeak(
        label: _parts[part].label,
        hours: _parts[part].hours,
        tasks: parts[part].tasks,
        focusMinutes: parts[part].minutes,
      ),
    );
  }

  /// Index of the total with the most work. The most recent one wins a tie.
  static int _best(List<_Total> totals) {
    var best = 0;
    for (var i = 1; i < totals.length; i++) {
      final a = totals[i], b = totals[best];
      if (a.score > b.score ||
          (a.score == b.score && a.latest.isAfter(b.latest))) {
        best = i;
      }
    }
    return best;
  }
}

class _Total {
  int tasks = 0;
  int minutes = 0;
  DateTime latest = DateTime(0);

  /// Whole numbers, so that equal amounts of work compare as equal
  int get score =>
      tasks * ProductivityAnalysisService._minutesPerTask + minutes;

  void add(DateTime at, int tasks, int minutes) {
    this.tasks += tasks;
    this.minutes += minutes;
    if (at.isAfter(latest)) latest = at;
  }
}
