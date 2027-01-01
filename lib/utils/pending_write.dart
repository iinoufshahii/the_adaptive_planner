import 'dart:async';

/// Waits for the server to confirm [write], but not for longer than [patience].
///
/// Firestore keeps a change on the device at once and sends it when it can, so
/// without a connection the confirmation never comes and a screen waiting for
/// it would hang. Returns false when the change is still waiting to be sent.
/// A change the server refuses within that time still throws.
Future<bool> savedOrQueued(
  Future<void> write, {
  Duration patience = const Duration(seconds: 6),
}) =>
    write.then((_) => true).timeout(patience, onTimeout: () => false);
