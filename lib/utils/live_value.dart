import 'dart:async';

/// Listens to [source] once and gives every listener the latest value first.
///
/// A Firestore stream made inside `build` starts a new read on every rebuild,
/// and one that is kept and listened to again stays empty. Keep a [LiveValue]
/// in the state of a screen instead, and [dispose] it with the screen.
class LiveValue<T> {
  LiveValue(Stream<T> source) {
    _subscription = source.listen(
      (value) => _tell((listener) => listener.add(value)),
      onError: (Object error, StackTrace stack) =>
          _tell((listener) => listener.addError(error, stack)),
    );
  }

  late final StreamSubscription<T> _subscription;
  final _listeners = <MultiStreamController<T>>{};
  void Function(MultiStreamController<T> listener)? _latest;

  late final Stream<T> stream = Stream.multi((listener) {
    _latest?.call(listener);
    _listeners.add(listener);
    listener.onCancel = () => _listeners.remove(listener);
  });

  void _tell(void Function(MultiStreamController<T> listener) event) {
    _latest = event;
    for (final listener in _listeners.toList()) {
      event(listener);
    }
  }

  void dispose() => _subscription.cancel();
}
