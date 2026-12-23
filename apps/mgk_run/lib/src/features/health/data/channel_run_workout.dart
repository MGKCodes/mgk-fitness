import 'dart:async';

import '../domain/run_heart.dart';
import '../domain/run_workout.dart';
import 'workout_channel.dart';

/// How long Finish waits for the workout to be saved. The run is already in the
/// log by then, so this bounds a pause on a button. The phone goes on saving
/// after it; the figures are what is given up.
const Duration kWorkoutEndTimeout = Duration(seconds: 6);

/// One run's [RunWorkout], over the channel. Made for a run and not reused.
///
/// **Every failure ends the same way, with nothing said.** There is nothing a
/// runner could do about one mid-run, iOS does not report a refused read, and
/// an error here may not carry a value anywhere (CLAUDE.md rule 6).
class ChannelRunWorkout implements RunWorkout {
  ChannelRunWorkout({
    WorkoutChannel channel = const WorkoutChannel(),
    Duration endTimeout = kWorkoutEndTimeout,
    DateTime Function() now = DateTime.now,
  }) : _channel = channel,
       _endTimeout = endTimeout,
       _now = now;

  final WorkoutChannel _channel;
  final Duration _endTimeout;
  final DateTime Function() _now;

  final StreamController<LiveHeart> _changes =
      StreamController<LiveHeart>.broadcast();
  final List<HeartSample> _samples = <HeartSample>[];
  StreamSubscription<Object?>? _events;
  Timer? _stale;

  LiveHeart _heart = const HeartOff();
  DateTime? _measuredAt;

  /// Start has been asked for and nothing has ended the session since.
  bool _wanted = false;
  bool _paused = false;

  @override
  Stream<LiveHeart> get heartChanges => _changes.stream;

  /// Judged against the clock as well as the timer, which iOS stops while the
  /// app is away.
  @override
  LiveHeart get heart {
    final at = _measuredAt;
    return _heart is HeartReading && at != null && _tooOld(at)
        ? const HeartLost()
        : _heart;
  }

  bool _tooOld(DateTime at) => _now().difference(at) >= kStaleHeartAfter;

  void _set(LiveHeart next) {
    if (_heart == next) return;
    _heart = next;
    _changes.add(next);
  }

  @override
  Future<void> start() async {
    if (_wanted) return;
    _wanted = true;
    try {
      await _channel.start();
      // Finished or discarded while the phone was starting. The channel keeps
      // calls in order, so that call has already ended the session.
      if (!_wanted) return;
      // Listened to only once a session is running: where there is no iPhone
      // half, listening is itself an error.
      _events = _channel.events.listen(_onEvent, onError: (Object _) {});
      if (_heart is HeartOff) _set(const HeartWaiting());
    } on Object {
      _letGo();
    }
  }

  @override
  Future<void> pause() async {
    _paused = true;
    await _tell(_channel.pause);
  }

  @override
  Future<void> resume() async {
    _paused = false;
    await _tell(_channel.resume);
  }

  Future<void> _tell(Future<void> Function() call) async {
    if (!_wanted) return;
    try {
      await call();
    } on Object {
      // A session that would not pause measures a little too much.
    }
  }

  @override
  Future<WorkoutFigures?> finish() async {
    if (!_wanted) return null;
    _letGo();
    try {
      final answer = await _channel.end().timeout(_endTimeout);
      // Only a workout Health says it has. One that could not be confirmed, as
      // when the phone is locked, has no figures here either.
      if (answer == null || answer['saved'] != 'yes') return null;
      return WorkoutFigures(
        averageBpm: _positive(answer['averageBpm'])?.round(),
        maximumBpm: _positive(answer['maximumBpm'])?.round(),
        activeKilocalories: _positive(answer['activeKilocalories']),
        samples: List<HeartSample>.of(_samples),
      );
    } on Object {
      return null;
    } finally {
      _samples.clear();
    }
  }

  /// Tells the phone even when no run started one, so a session warmed up for
  /// a run that never began is ended too.
  @override
  Future<void> discard() async {
    _letGo();
    _samples.clear();
    try {
      await _channel.discard();
    } on Object {
      // Nothing was running, or it will be found at the next launch.
    }
  }

  void _letGo() {
    _wanted = false;
    unawaited(_events?.cancel());
    _events = null;
    _stale?.cancel();
    _stale = null;
    _set(const HeartOff());
  }

  void _onEvent(Object? event) {
    if (!_wanted || event is! Map) return;
    switch (event['type']) {
      case 'heartRate':
        final bpm = _positive(event['bpm']);
        final at = event['measuredAtMs'];
        if (bpm == null || at is! num) return;
        _onReading(bpm, DateTime.fromMillisecondsSinceEpoch(at.toInt()));
      // 'energy' is also sent, a running total. No screen shows it live, so it
      // is not kept: the figure stored is the one the saved workout has.
      case 'lost':
        // It will not come back, and what it had collected went with it.
        _samples.clear();
        _letGo();
    }
  }

  void _onReading(double bpm, DateTime at) {
    if (!_paused) _samples.add(HeartSample(at: at, bpm: bpm));
    final newest = _measuredAt;
    if (newest != null && at.isBefore(newest)) return;
    _measuredAt = at;
    _stale?.cancel();
    if (_tooOld(at)) {
      _set(const HeartLost());
      return;
    }
    _set(HeartReading(bpm.round()));
    final age = _now().difference(at);
    _stale = Timer(
      age.isNegative ? kStaleHeartAfter : kStaleHeartAfter - age,
      () => _set(const HeartLost()),
    );
  }

  /// A figure, or null. Zero and nonsense are both "nothing measured".
  static double? _positive(Object? value) =>
      value is num && value.isFinite && value > 0 ? value.toDouble() : null;
}

/// Ends a workout session iOS kept alive after the app was closed mid-run, and
/// saves nothing: the recovered run stands on what was on disk. Never throws.
Future<void> endLeftoverWorkout([
  WorkoutChannel channel = const WorkoutChannel(),
]) async {
  try {
    await channel.endLeftover();
  } on Object {
    // No iPhone half, or nothing to end.
  }
}
