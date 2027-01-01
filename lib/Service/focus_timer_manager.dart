// lib/services/focus_timer_manager.dart

import 'dart:async';

import 'package:adaptive_planner/models/focus_session.dart';
import 'package:adaptive_planner/Service/focus_clock.dart';
import 'package:adaptive_planner/Service/focus_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Represents different phases of the Pomodoro timer cycle.
enum PomodoroPhase {
  /// No active session
  idle,

  /// Active work session
  work,

  /// Short break (5 minutes)
  shortBreak,

  /// Long break (15 minutes)
  longBreak
}

/// Manages Pomodoro focus timer state and persistence.
///
/// Provides a singleton instance that tracks focus sessions across the app.
/// Automatically persists session data to Firestore and provides real-time
/// updates to listeners about timer progress and phase changes.
///
/// Usage:
/// ```dart
/// final manager = FocusTimerManager();
/// await manager.loadPrefs();
/// manager.startWork();
/// manager.addListener(() {
///   print('Time remaining: ${manager.remainingSeconds}s');
/// });
/// ```
class FocusTimerManager extends ChangeNotifier {
  static final FocusTimerManager _instance = FocusTimerManager._internal();
  factory FocusTimerManager() => _instance;

  FocusTimerManager._internal() : this._(FocusService(), FirebaseAuth.instance);

  @visibleForTesting
  FocusTimerManager.forTest({
    required FocusService service,
    required FirebaseAuth auth,
    required DateTime Function() now,
  }) : this._(service, auth, now);

  FocusTimerManager._(this._focusService, this._auth,
      [this._now = DateTime.now])
      : _clock = FocusClock(now: _now),
        _userId = _auth.currentUser?.uid {
    // The timer outlives the screens, so it must not carry one person's
    // session or settings over to the next account on the same device.
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user?.uid == _userId) return;
      _userId = user?.uid;
      _prefs = null;
      reset();
      if (user != null) loadPrefs();
    });
  }

  final FocusService _focusService;
  final FirebaseAuth _auth;
  final DateTime Function() _now;
  final FocusClock _clock;
  late final StreamSubscription<User?> _authSubscription;
  String? _userId;

  Timer? _ticker;
  PomodoroPhase _phase = PomodoroPhase.idle;
  int _completedBlocks = 0;
  UserFocusPrefs? _prefs;
  bool _isPaused = false;
  String? _activeSessionId;
  int _lastPersistedMinutes = 0;
  DateTime? _lastSync;
  int? _customShortBreak;
  int? _customLongBreak;
  String? _taskId;
  String? _taskTitle;

  /// Current phase of the timer.
  PomodoroPhase get phase => _phase;

  /// Length of the current phase, or of the next work block when idle.
  int get phaseSeconds => switch (_phase) {
        PomodoroPhase.shortBreak => _shortBreakMinutes * 60,
        PomodoroPhase.longBreak => _longBreakMinutes * 60,
        _ => (_prefs?.workMinutes ?? 0) * 60,
      };

  /// Seconds left in the current phase, rounded up to the next second.
  int get remainingSeconds => _phase == PomodoroPhase.idle
      ? phaseSeconds
      : (_clock.remaining.inMilliseconds / 1000).ceil();

  /// Whether the timer is currently paused.
  bool get isPaused => _isPaused;

  /// User's focus session preferences.
  UserFocusPrefs? get prefs => _prefs;

  /// Title of the task this session was started from, if any.
  String? get taskTitle => _taskTitle;

  /// Whether this session uses its own break lengths.
  bool get hasCustomBreaks =>
      _customShortBreak != null || _customLongBreak != null;

  int get _shortBreakMinutes =>
      _customShortBreak ?? _prefs?.shortBreakMinutes ?? 0;
  int get _longBreakMinutes =>
      _customLongBreak ?? _prefs?.longBreakMinutes ?? 0;

  /// Minutes saved for the current work block, for the dashboard. Zero once
  /// the day changes, so yesterday's minutes don't show up today.
  int get savedCurrentBlockMinutes {
    final synced = _lastSync;
    if (synced == null) return 0;
    final now = _now();
    final sameDay = synced.year == now.year &&
        synced.month == now.month &&
        synced.day == now.day;
    return sameDay ? _lastPersistedMinutes : 0;
  }

  /// Timestamp of last sync with Firestore.
  DateTime? get lastSync => _lastSync;

  /// Loads the signed-in user's focus preferences. Does nothing when signed
  /// out, when the account changes while they are loading, or when they can't
  /// be read.
  Future<void> loadPrefs() async {
    final uid = _userId;
    if (uid == null) return;
    try {
      final loaded = await _focusService.focusPrefsStream(uid).first;
      if (uid != _userId) return;
      _prefs = loaded;
      notifyListeners();
    } catch (e) {
      debugPrint('Focus settings not loaded: $e');
    }
  }

  /// Uses different break lengths until the session is reset or ended.
  void setCustomBreaks({int? shortMinutes, int? longMinutes}) {
    _customShortBreak = shortMinutes;
    _customLongBreak = longMinutes;
    notifyListeners();
  }

  @visibleForTesting
  void tick() {
    if (_phase == PomodoroPhase.idle || _isPaused) return;
    if (_clock.isDone) {
      _onPhaseComplete();
    } else if (_phase == PomodoroPhase.work &&
        _clock.elapsed.inMinutes > _lastPersistedMinutes) {
      unawaited(_saveProgress());
    }
    notifyListeners();
  }

  /// Starts a new work block and its session record, for a task when
  /// [taskId] is given. Does nothing until the preferences are loaded.
  void startWork({String? taskId, String? taskTitle}) {
    final uid = _userId;
    if (_prefs == null || uid == null) return;
    if (taskId != null) {
      _taskId = taskId;
      _taskTitle = taskTitle;
    }
    _startPhase(PomodoroPhase.work);
    _lastPersistedMinutes = 0;
    _lastSync = null;
    final start = _now();
    _activeSessionId = _focusService.createSession(FocusSession(
      userId: uid,
      start: start,
      end: start, // Moves forward as the block runs
      durationMinutes: 0,
      taskId: _taskId,
    ));
    notifyListeners();
  }

  void _startPhase(PomodoroPhase phase) {
    _phase = phase;
    _isPaused = false;
    _clock.start(Duration(seconds: phaseSeconds));
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Pauses the current phase and saves the study time so far.
  void pause() {
    if (_phase == PomodoroPhase.idle || _isPaused) return;
    _isPaused = true;
    _clock.pause();
    unawaited(_saveProgress());
    notifyListeners();
  }

  /// Resumes a paused timer.
  void resume() {
    if (_phase == PomodoroPhase.idle || !_isPaused) return;
    _isPaused = false;
    _clock.resume();
    notifyListeners();
  }

  /// Stops the timer and forgets this round of blocks.
  ///
  /// If [clearSaved] is true, also clears the minutes shown on the dashboard.
  void reset({bool clearSaved = true}) {
    _ticker?.cancel();
    _phase = PomodoroPhase.idle;
    _isPaused = false;
    _completedBlocks = 0;
    _activeSessionId = null;
    _customShortBreak = null;
    _customLongBreak = null;
    _taskId = null;
    _taskTitle = null;
    if (clearSaved) {
      _lastPersistedMinutes = 0;
      _lastSync = null;
    }
    notifyListeners();
  }

  /// Saves the study time so far and ends the session, keeping
  /// [savedCurrentBlockMinutes] for the dashboard.
  Future<void> saveAndEnd() async {
    final saving = _saveProgress();
    reset(clearSaved: false);
    await saving;
  }

  /// Saves the study time of the running work block. Breaks have no session,
  /// so nothing is written for them.
  Future<void> _saveProgress() async {
    final sessionId = _activeSessionId;
    if (sessionId == null) return;
    final now = _now();
    final minutes = _clock.elapsed.inMinutes;
    _lastPersistedMinutes = minutes;
    _lastSync = now;
    try {
      await _focusService.updateSession(
        sessionId,
        end: now,
        durationMinutes: minutes,
      );
    } catch (e) {
      debugPrint('Focus time not saved: $e');
    }
  }

  void _onPhaseComplete() {
    if (_phase == PomodoroPhase.work) {
      unawaited(_saveProgress());
      _activeSessionId = null; // The break must not change this block's time
      _completedBlocks++;
      _startPhase(
          earnsLongBreak(_completedBlocks, _prefs?.longBreakInterval ?? 0)
              ? PomodoroPhase.longBreak
              : PomodoroPhase.shortBreak);
    } else {
      // Ready for the next block. The block count is kept, so the long break
      // is reached.
      _ticker?.cancel();
      _phase = PomodoroPhase.idle;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _authSubscription.cancel();
    super.dispose();
  }
}
