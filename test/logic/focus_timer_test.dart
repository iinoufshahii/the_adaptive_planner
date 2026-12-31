import 'package:adaptive_planner/Service/focus_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime t;
  late FocusClock clock;
  void pass(int minutes) => t = t.add(Duration(minutes: minutes));

  setUp(() {
    t = DateTime(2026, 5, 13, 10);
    clock = FocusClock(now: () => t);
  });

  test('counts down using real time', () {
    clock.start(const Duration(minutes: 25));
    pass(10);
    expect(clock.remaining, const Duration(minutes: 15));
    expect(clock.elapsed, const Duration(minutes: 10));
  });

  test('paused time does not count as study time', () {
    clock.start(const Duration(minutes: 25));
    pass(10);
    clock.pause();
    pass(60);
    clock.resume();
    pass(5);
    expect(clock.elapsed, const Duration(minutes: 15));
    expect(clock.remaining, const Duration(minutes: 10));
  });

  test('time after the end is not counted', () {
    clock.start(const Duration(minutes: 25));
    pass(300);
    expect(clock.isDone, isTrue);
    expect(clock.elapsed, const Duration(minutes: 25));
    expect(clock.remaining, Duration.zero);
  });

  test('pausing twice changes nothing', () {
    clock.start(const Duration(minutes: 25));
    pass(5);
    clock.pause();
    pass(5);
    clock.pause();
    expect(clock.elapsed, const Duration(minutes: 5));
  });

  test('every fourth work block earns a long break', () {
    expect(
        [for (var i = 1; i <= 8; i++) earnsLongBreak(i, 4)],
        [false, false, false, true, false, false, false, true]);
  });

  test('a zero interval never earns a long break', () {
    expect(earnsLongBreak(4, 0), isFalse);
  });
}
