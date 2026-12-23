import 'package:mgk_units/mgk_units.dart';

import '../../coaching/domain/pace_model.dart';
import '../../coaching/domain/session_steps.dart' show RunStep;
import '../../coaching/domain/training_plan.dart';
import '../../recording/domain/live_metrics.dart' show kPaceMarginShare;
import '../../recording/domain/run_split.dart';
import '../../recording/domain/shown_splits.dart';
import 'cue_words.dart';

/// How long a runner is outside the range before it is mentioned.
const Duration kOutsideFor = Duration(seconds: 20);

/// How long before the pace is mentioned again.
const Duration kPaceQuietFor = Duration(minutes: 2);

/// The least time between any line and one about the pace.
const Duration kPaceAfterLine = Duration(seconds: 10);

/// Where the run has got to, as the running screen knows it.
class CueMoment {
  const CueMoment({
    required this.elapsed,
    required this.meters,
    this.step,
    this.stepIndex = 0,
    this.leftMeters,
    this.leftTime,
    this.splits = const <RunSplit>[],
    this.pace,
    this.band,
    this.capped = false,
  });

  final Duration elapsed;
  final double meters;

  /// The step under way, in a session of steps. Null once they are all done.
  final RunStep? step;
  final int stepIndex;
  final double? leftMeters;
  final Duration? leftTime;

  /// In the runner's unit, the last one part way through.
  final List<RunSplit> splits;

  /// The pace now. Null where there is none, or where it is too soon to judge
  /// anybody by it.
  final Pace? pace;

  /// The range to hold, or null where there is none.
  final PaceBand? band;

  /// Only the fast end of [band] counts, as on an easy run.
  final bool capped;
}

/// Works out what to say, if anything, as a run goes on.
///
/// Pure: the same moments always give the same lines. It speaks nothing itself
/// and knows no clock but the run's own. The caller does not ask while the run
/// is paused.
class RunCues {
  RunCues({
    required this.unit,
    this.stepped = false,
    this.sessionName,
    this.sessionMeters,
    this.raceMeters,
  });

  final UnitSystem unit;

  /// A session of more than one step.
  final bool stepped;

  /// What a session that is one run is called. Null for a free run or a race.
  final String? sessionName;

  /// How far it is, as the runner was told.
  final double? sessionMeters;
  final double? raceMeters;

  bool _begun = false;
  bool _done = false;
  int? _step;
  final Set<int> _nearlySaid = <int>{};
  int _wholes = 0;

  /// Which side of the range the runner is on, and since when.
  PaceSide? _side;
  Duration _since = Duration.zero;
  Duration? _paceSaid;
  Duration? _lineSaid;

  /// The line for [now], or null when there is nothing to say. Never more than
  /// one: a step comes before a distance, and either before the pace.
  String? next(CueMoment now) {
    // Kept up to date whatever else is said.
    final String? pace = _pace(now);
    final String? line = (stepped ? _stepLine(now) : _wholeLine(now)) ?? pace;
    _begun = true;
    if (line == null) return null;
    if (identical(line, pace)) _paceSaid = now.elapsed;
    _lineSaid = now.elapsed;
    return line;
  }

  /// The line for a skip that has been taken back, with the runner on the step
  /// they were on before it.
  String? wentBack(CueMoment now) {
    final RunStep? step = now.step;
    _step = now.stepIndex;
    _side = null;
    _lineSaid = now.elapsed;
    return step == null ? null : CueWords.backTo(step);
  }

  String? _stepLine(CueMoment now) {
    final RunStep? step = now.step;
    if (step == null) return _finished();
    if (_step != now.stepIndex) {
      _step = now.stepIndex;
      return CueWords.step(step, unit, capped: now.capped);
    }
    if (_nearlySaid.contains(_step)) return null;
    final String? line = _nearlyThere(now, step.step);
    if (line != null) _nearlySaid.add(_step!);
    return line;
  }

  /// Before a rep or a block ends, and before a jog does. Not where the moment
  /// has all but gone by, nor on a step too short to have a middle.
  String? _nearlyThere(CueMoment now, SingleStep step) {
    if (now.leftTime case final Duration left) {
      final int s = left.inMilliseconds;
      return s <= 10000 && s > 6000 && step.duration!.inSeconds >= 30
          ? CueWords.tenSeconds
          : null;
    }
    final double? left = now.leftMeters;
    if (left == null || step.role != StepRole.work) return null;
    final double near = CueWords.nearlyThereMeters(unit);
    return left <= near && left > near / 2 && step.distanceMeters! >= 3 * near
        ? CueWords.nearlyThere(unit)
        : null;
  }

  String? _wholeLine(CueMoment now) {
    if (!_begun) {
      final String? name = sessionName;
      if (name == null) return null;
      return CueWords.session(
        name,
        unit,
        meters: sessionMeters,
        band: now.band,
        capped: now.capped,
      );
    }
    final double? target = sessionMeters;
    final String line = <String?>[
      _split(now),
      if (target != null && now.meters >= target) _finished(),
    ].nonNulls.join(' ');
    return line.isEmpty ? null : line;
  }

  String? _split(CueMoment now) {
    final int whole = now.splits.where((s) => !isPartSplit(s, unit)).length;
    // Two in one go, after a gap, are one line about the later.
    if (whole <= _wholes) return null;
    _wholes = whole;
    final String line = CueWords.split(
      whole,
      now.splits[whole - 1].duration,
      unit,
    );
    final double? race = raceMeters;
    if (race == null || now.meters <= 0) return line;
    // Every second one in a short race and every fifth in a long one, and not
    // with the finish in sight.
    final int every = race <= 10500 ? 2 : 5;
    if (whole % every != 0 || race - now.meters < splitMetersFor(unit) / 2) {
      return line;
    }
    final Duration finish = Duration(
      milliseconds: (now.elapsed.inMilliseconds * race / now.meters).round(),
    );
    return '$line ${CueWords.projected(finish)}';
  }

  String? _finished() {
    if (_done) return null;
    _done = true;
    return CueWords.done;
  }

  String? _pace(CueMoment now) {
    final PaceSide? side = _sideOf(now);
    if (side != _side || (stepped && _step != now.stepIndex)) {
      _side = side;
      _since = now.elapsed;
    }
    if (side == null || now.elapsed - _since < kOutsideFor) return null;
    if (_within(now, _paceSaid, kPaceQuietFor)) return null;
    if (_within(now, _lineSaid, kPaceAfterLine)) return null;
    return side == PaceSide.fast ? CueWords.easeOff : CueWords.pickUp;
  }

  static bool _within(CueMoment now, Duration? last, Duration least) =>
      last != null && now.elapsed - last < least;

  /// Null inside the range, and inside the margin the screen allows round it.
  static PaceSide? _sideOf(CueMoment now) {
    final PaceBand? band = now.band;
    final Pace? pace = now.pace;
    if (band == null || pace == null) return null;
    final double slow = band.slow.secondsPerKilometer;
    final double fast = band.fast.secondsPerKilometer;
    final double margin = (slow - fast) * kPaceMarginShare;
    if (pace.secondsPerKilometer < fast - margin) return PaceSide.fast;
    if (now.capped || pace.secondsPerKilometer <= slow + margin) return null;
    return PaceSide.slow;
  }
}

/// Which end of the range a pace is past.
enum PaceSide { slow, fast }
