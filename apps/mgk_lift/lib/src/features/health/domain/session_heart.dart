import 'dart:async';

import 'package:mgk_health/mgk_health.dart';

import 'session_figures.dart';

/// How long a session may go without a set before its workout is ended.
///
/// A live workout keeps the sensor and the phone awake. A session somebody
/// forgot to finish would do that all night.
const Duration kHeartQuietAfter = Duration(minutes: 60);

/// The workout that runs beside the open session, from its start to its end.
///
/// **A session never depends on this.** The recorder calls it after its own
/// writes, nothing here throws, and only [finish] is worth waiting for, which
/// answers within the six seconds the package gives it.
///
/// **One session to a workout, and one process.** What is measured is held in
/// memory, so a session reopened after the app was closed has none: [finish]
/// answers for the session [begin] was called with and for no other, and a
/// workout is never started for a session already under way.
///
/// Made once, in `main`: rebuilding the app must not lose a running workout.
class SessionHeart {
  SessionHeart({
    required LiveWorkout Function() workout,
    Future<bool> Function()? allowed,
    DateTime Function() now = DateTime.now,
    this.quietAfter = kHeartQuietAfter,
  }) : _workout = workout,
       _allowed = allowed,
       _now = now;

  /// A new one each time: a [LiveWorkout] is not used twice.
  final LiveWorkout Function() _workout;

  /// Whether the lifter has been through the Health question. Somebody who
  /// said not now gets no workout at all.
  final Future<bool> Function()? _allowed;
  final DateTime Function() _now;
  final Duration quietAfter;

  final StreamController<LiveHeart> _changes =
      StreamController<LiveHeart>.broadcast();
  _Beside? _beside;

  /// What a screen can say about the heart now.
  LiveHeart get heart {
    final beside = _beside;
    if (beside == null || beside.quiet != null) return const HeartOff();
    return beside.workout?.heart ?? const HeartOff();
  }

  Stream<LiveHeart> get changes => _changes.stream;

  /// Starts a workout beside the session just started.
  void begin(String sessionId) {
    // Left by a session that went some other way than Finish or Discard.
    discard();
    final beside = _Beside(sessionId, _now());
    _beside = beside;
    unawaited(_start(beside));
  }

  Future<void> _start(_Beside beside) async {
    try {
      if (!(await _allowed?.call() ?? true)) return;
      // Finished or discarded while that was being read.
      if (_beside != beside) return;
      final workout = _workout();
      beside
        ..workout = workout
        ..listening = workout.heartChanges.listen((_) => _onChange(beside));
      _wait(beside);
      await workout.start();
    } on Object {
      // No figures for this session, and nothing to say about it.
    }
  }

  void _onChange(_Beside beside) {
    if (_beside != beside) return;
    _endIfForgotten(beside);
    _changes.add(heart);
  }

  /// A set was logged: the session is not forgotten.
  void setLogged() {
    final beside = _beside;
    if (beside == null) return;
    // First, so a set logged in the morning does not carry on a workout that
    // should have ended in the night.
    _endIfForgotten(beside);
    beside.lastSet = _now();
    _wait(beside);
  }

  /// Looks again when the hour is up. A timer alone would not do: iOS stops
  /// them while the app is away, so every change of the heart looks too.
  void _wait(_Beside beside) {
    beside.forgotten?.cancel();
    if (beside.workout == null || beside.quiet != null) return;
    final left = quietAfter - _now().difference(beside.lastSet);
    beside.forgotten = Timer(left.isNegative ? Duration.zero : left, () {
      _endIfForgotten(beside);
      _wait(beside);
    });
  }

  /// Ends the workout of a session nothing has been logged in for
  /// [quietAfter]. Its figures wait for Finish, and it is not started again.
  void _endIfForgotten(_Beside beside) {
    final workout = beside.workout;
    if (workout == null || beside.quiet != null) return;
    if (_now().difference(beside.lastSet) < quietAfter) return;
    beside
      ..quiet = _figures(workout)
      ..letGo();
    _changes.add(const HeartOff());
  }

  /// Ends the workout and answers with what it measured, or with nothing: for
  /// a session with no workout, or one from before the app was closed.
  Future<SessionFigures> finish(String sessionId) async {
    final beside = _beside;
    if (beside == null || beside.sessionId != sessionId) {
      return SessionFigures.none;
    }
    _beside = null;
    beside.letGo();
    _changes.add(const HeartOff());
    final workout = beside.workout;
    if (workout == null) return SessionFigures.none;
    return beside.quiet ?? _figures(workout);
  }

  /// Ends the workout and keeps nothing.
  void discard() {
    final beside = _beside;
    if (beside == null) return;
    _beside = null;
    beside.letGo();
    _changes.add(const HeartOff());
    // One ended for want of a set is already Health's.
    if (beside.quiet == null) unawaited(_discard(beside.workout));
  }

  static Future<void> _discard(LiveWorkout? workout) async {
    try {
      await workout?.discard();
    } on Object {
      // Nothing was kept here either way.
    }
  }

  static Future<SessionFigures> _figures(LiveWorkout workout) async {
    try {
      final figures = await workout.finish();
      if (figures == null) return SessionFigures.none;
      return SessionFigures(
        averageBpm: figures.averageBpm,
        maximumBpm: figures.maximumBpm,
        activeKilocalories: figures.activeKilocalories,
      );
    } on Object {
      return SessionFigures.none;
    }
  }
}

/// A session and the workout beside it.
class _Beside {
  _Beside(this.sessionId, this.lastSet);

  final String sessionId;

  /// When the last set was logged, or the session started.
  DateTime lastSet;

  LiveWorkout? workout;
  StreamSubscription<LiveHeart>? listening;
  Timer? forgotten;

  /// The figures of a workout ended before its session.
  Future<SessionFigures>? quiet;

  void letGo() {
    forgotten?.cancel();
    unawaited(listening?.cancel());
  }
}
