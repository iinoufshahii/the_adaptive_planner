import 'package:adaptive_planner/Service/productivity_analysis_service.dart';
import 'package:adaptive_planner/models/focus_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 31, 12); // a Thursday
  final service = ProductivityAnalysisService();

  FocusSession focus(DateTime start, int minutes) => FocusSession(
        userId: 'u1',
        start: start,
        end: start.add(Duration(minutes: minutes)),
        durationMinutes: minutes,
      );

  test('the best day and time are where the most tasks were finished', () {
    final result = service.analyze(now: now, completedAt: [
      DateTime(2026, 12, 21, 22), // Monday night
      for (var i = 0; i < 5; i++) DateTime(2026, 12, 22, 9, i), // Tuesday
    ]);
    expect(result.bestDay?.label, 'Tuesday');
    expect(result.bestTime?.label, 'Morning');
    expect(result.bestTime?.hours, '8–11 am');
    expect(result.bestDay?.tasks, 5);
  });

  test('best day and best time are worked out separately', () {
    final result = service.analyze(now: now, completedAt: [
      DateTime(2026, 12, 21, 9),
      DateTime(2026, 12, 21, 15),
      DateTime(2026, 12, 21, 18),
      DateTime(2026, 12, 22, 18),
      DateTime(2026, 12, 23, 18),
    ]);
    expect(result.bestDay?.label, 'Monday');
    expect(result.bestTime?.label, 'Evening');
  });

  test('25 minutes of focus counts as much as one finished task', () {
    final result = service.analyze(now: now, completedAt: [
      DateTime(2026, 12, 22, 9),
      DateTime(2026, 12, 22, 10),
    ], sessions: [
      focus(DateTime(2026, 12, 25, 15), 75),
    ]);
    expect(result.bestDay?.label, 'Friday');
    expect(result.bestTime?.label, 'Afternoon');
    expect(result.bestDay?.focusMinutes, 75);
  });

  test('sessions with no focus time are ignored', () {
    final result = service.analyze(now: now, sessions: [
      for (var i = 0; i < 5; i++) focus(DateTime(2026, 12, 25, 15, i), 0),
    ]);
    expect(result.bestDay, isNull);
  });

  test('a tie goes to the day worked on most recently', () {
    final result = service.analyze(now: now, completedAt: [
      DateTime(2026, 12, 28, 9),
      DateTime(2026, 12, 28, 9),
      DateTime(2026, 12, 22, 15),
      DateTime(2026, 12, 22, 15),
    ]);
    expect(result.bestDay?.label, 'Monday');
    expect(result.bestTime?.label, 'Morning');
  });

  test('gives no answer until there are three pieces of work', () {
    final two = [DateTime(2026, 12, 28, 9), DateTime(2026, 12, 29, 9)];
    expect(service.analyze(now: now, completedAt: two).bestDay, isNull);
    expect(
        service.analyze(
            now: now,
            completedAt: [...two, DateTime(2026, 12, 29, 10)]).bestDay,
        isNotNull);
    expect(service.analyze(now: now).bestTime, isNull);
  });

  test('work from more than 90 days ago no longer counts', () {
    final result = service.analyze(now: now, completedAt: [
      for (var i = 0; i < 9; i++) DateTime(2026, 8, 3, 22, i),
      DateTime(2026, 12, 22, 9),
      DateTime(2026, 12, 22, 9),
      DateTime(2026, 12, 23, 9),
    ]);
    expect(result.bestDay?.label, 'Tuesday');
  });

  test('every hour of the day falls in the right part', () {
    String at(int hour) => service
        .analyze(now: now, completedAt: [
          for (var i = 0; i < 3; i++) DateTime(2026, 12, 22, hour, i),
        ])
        .bestTime!
        .label;
    expect([0, 4, 5, 7, 8, 11, 14, 17, 20, 21, 23].map(at), [
      'Late Night',
      'Late Night',
      'Early Morning',
      'Early Morning',
      'Morning',
      'Midday',
      'Afternoon',
      'Evening',
      'Evening',
      'Night',
      'Night',
    ]);
  });

  test('the summary names the work behind the answer', () {
    const peak = WorkPeak(label: 'Tuesday', tasks: 1, focusMinutes: 125);
    expect(peak.summary, '1 task · 2h 5m focus');
    expect(const WorkPeak(label: 'x', tasks: 3).summary, '3 tasks');
    expect(const WorkPeak(label: 'x', focusMinutes: 40).summary, '40m focus');
  });
}
