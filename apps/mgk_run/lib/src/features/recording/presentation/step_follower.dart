import '../../coaching/domain/session_steps.dart';
import '../../coaching/domain/training_plan.dart';

/// Which step of the session the runner is on, worked out from how far and how
/// long they have run.
///
/// For the screen only. Nothing here is saved, nothing tells the recorder, and
/// the run is recorded the same whatever it says. It reads the steps derived in
/// Dart and never a model (docs/run-2.0.0.md, 5.2).
///
/// A step is over when its distance or its time has gone by. A runner who
/// started a rep late or cut a jog short says so with [skip].
class StepFollower {
  StepFollower(List<SessionStep> steps) : _steps = expandSteps(steps);

  final List<RunStep> _steps;
  int _index = 0;

  double _startMeters = 0;
  Duration _startedAt = Duration.zero;
  double _meters = 0;
  Duration _elapsed = Duration.zero;

  /// Where it was before the last [skip].
  ({int index, double meters, Duration at})? _before;

  /// Whether there is a step after this one to go to.
  bool get canSkip => _index < _steps.length - 1;

  /// The step under way is over, and the next one starts here.
  ///
  /// Pressed as a step ends by itself, it goes to the step after the one the
  /// runner was looking at and not one further. False when there is no next
  /// step.
  bool skip(double meters, Duration elapsed) {
    if (!canSkip) return false;
    final before = (index: _index, meters: _startMeters, at: _startedAt);
    update(meters, elapsed);
    if (_index == before.index) _index++;
    _startMeters = meters;
    _startedAt = elapsed;
    _before = before;
    return true;
  }

  /// Takes the last [skip] back, as though it had not been pressed. False when
  /// there is none to take back.
  bool unskip() {
    final before = _before;
    if (before == null) return false;
    _before = null;
    _index = before.index;
    _startMeters = before.meters;
    _startedAt = before.at;
    update(_meters, _elapsed);
    return true;
  }

  /// Moves on to wherever [meters] and [elapsed] put the runner. True when the
  /// step changed.
  bool update(double meters, Duration elapsed) {
    final int before = _index;
    _meters = meters;
    _elapsed = elapsed;
    while (_index < _steps.length) {
      final SingleStep step = _steps[_index].step;
      if (step.distanceMeters case final double length) {
        if (meters < _startMeters + length) break;
        // From where the step ended, so a long gap between two fixes does not
        // push every later step back.
        _startMeters += length;
        _startedAt = elapsed;
      } else {
        final Duration length = step.duration!;
        if (elapsed < _startedAt + length) break;
        _startedAt += length;
        _startMeters = meters;
      }
      _index++;
    }
    return _index != before;
  }

  /// The step being run, or null once they are all done.
  RunStep? get current => _index < _steps.length ? _steps[_index] : null;

  /// What comes after it.
  RunStep? get next => _index + 1 < _steps.length ? _steps[_index + 1] : null;

  bool get onFirst => _index == 0;

  /// The place of [current] in the session, counting from 0.
  int get index => _index;

  /// How long this step has been going.
  Duration get inStep => _elapsed - _startedAt;

  /// What is left of a measured step, or null for a timed one.
  double? get leftMeters {
    final double? length = current?.step.distanceMeters;
    if (length == null) return null;
    return (_startMeters + length - _meters).clamp(0, length);
  }

  /// What is left of a timed step, or null for a measured one.
  Duration? get leftTime {
    final Duration? length = current?.step.duration;
    if (length == null) return null;
    final Duration left = _startedAt + length - _elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// The bar over the figures: one part to a rep where the session has reps,
  /// one to a step where it has not, and how far the part under way has got.
  ({int total, int completed, double current}) get progress {
    final RunStep? now = current;
    final int? reps = _steps.map((s) => s.of).nonNulls.firstOrNull;
    if (reps == null) {
      return (total: _steps.length, completed: _index, current: _through);
    }
    if (now == null) return (total: reps, completed: reps, current: 0);
    if (now.rep case final int rep) {
      final bool working = now.step.role != StepRole.recovery;
      return (
        total: reps,
        completed: working ? rep - 1 : rep,
        current: working ? _through : 0,
      );
    }
    final bool before = _steps.indexWhere((s) => s.rep != null) > _index;
    return (total: reps, completed: before ? 0 : reps, current: 0);
  }

  /// How far through what comes before the first rep, from 0 to 1. Null where
  /// the session has no reps, or starts on one.
  double? get lead {
    final int first = _steps.indexWhere((s) => s.rep != null);
    if (first <= 0) return null;
    return _index >= first ? 1 : (_index + _through) / first;
  }

  /// How far through what comes after the last rep and its jog. Null where
  /// the session has no reps, or ends on them.
  double? get tail {
    final int last = _steps.lastIndexWhere((s) => s.rep != null);
    final int after = _steps.length - 1 - last;
    if (last < 0 || after == 0) return null;
    if (_index <= last) return 0;
    return _index >= _steps.length ? 1 : (_index - last - 1 + _through) / after;
  }

  double get _through {
    final SingleStep? step = current?.step;
    if (step == null) return 0;
    if (step.distanceMeters case final double length) {
      return length <= 0 ? 0 : ((_meters - _startMeters) / length).clamp(0, 1);
    }
    final int length = step.duration!.inMilliseconds;
    return length <= 0 ? 0 : (inStep.inMilliseconds / length).clamp(0, 1);
  }
}
