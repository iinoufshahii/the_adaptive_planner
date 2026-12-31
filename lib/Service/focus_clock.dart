/// Measures one timer block from the real clock. Pauses are left out, and a
/// block never runs past its length, so a sleeping phone or a throttled
/// browser tab can't add or lose study time.
library;

class FocusClock {
  FocusClock({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  Duration _length = Duration.zero;
  Duration _banked = Duration.zero;
  DateTime? _runningSince;

  void start(Duration length) {
    _length = length;
    _banked = Duration.zero;
    _runningSince = _now();
  }

  void pause() {
    _banked = elapsed;
    _runningSince = null;
  }

  void resume() => _runningSince ??= _now();

  Duration get elapsed {
    final since = _runningSince;
    final total =
        since == null ? _banked : _banked + _now().difference(since);
    return total > _length ? _length : total;
  }

  Duration get remaining => _length - elapsed;

  bool get isDone => remaining <= Duration.zero;
}

/// Whether the break after work block number [completedBlocks] is a long one.
bool earnsLongBreak(int completedBlocks, int interval) =>
    interval > 0 && completedBlocks > 0 && completedBlocks % interval == 0;
