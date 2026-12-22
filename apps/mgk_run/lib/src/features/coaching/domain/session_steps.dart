import 'dart:math' as math;

import 'package:mgk_units/mgk_units.dart';

import 'pace_model.dart';
import 'session_effort.dart';
import 'training_plan.dart';

/// What a session is made of, worked out in **Dart, never the LLM**.
///
/// The model proposes a kind and a distance for a day and nothing else. This
/// file turns those two numbers, and the runner's paces where they are known,
/// into the ordered steps a runner follows. The same inputs always give the
/// same steps: there is no clock and no randomness here.
///
/// **The rules are our own and are all in this file.** No published schedule
/// or table is reproduced (ADR-0003). They are:
///
/// 1. **Easy, long and recovery runs are one steady block** for the whole
///    distance. There is nothing in them to break up.
/// 2. **A time trial is one block at race effort** for the whole distance. The
///    distance belongs to the event (a parkrun is 5 km), so a warm-up cannot
///    be taken out of it.
/// 3. **Steady (marathon pace) is warm-up, one unbroken block, cool-down.** The
///    block is 60% of the session, at most 20 km, rounded down to 500 m.
/// 4. **Threshold is warm-up, repeats, cool-down.** The work aims at half the
///    session, at most 8 km: 1 km reps with a 90 second jog, or, once there
///    are 6 km of work, 2 km reps with a 2 minute jog.
/// 5. **Intervals are warm-up, repeats, cool-down.** The work aims at 40% of
///    the session, at most 5 km: 400 m reps with a 90 second jog, 800 m reps
///    with 2 minutes from 2.4 km of work, 1 km reps with 2 and a half minutes
///    from 5 km.
/// 6. **The number of reps is the whole ones that fit** in the work, never
///    rounded up, and fewer if the jogs would leave under 1.25 km for the
///    warm-up and cool-down. Every rep has its jog, the last one included.
///    When fewer than two fit, the work is one unbroken block instead.
/// 7. **The warm-up and cool-down share what is left.** The warm-up takes two
///    thirds, to the nearest 500 m, between 1 and 3 km. The cool-down takes the
///    rest, to the nearest 500 m, and at least 500 m. **When more than 6 km is
///    left** the 3 km ceiling gives way and the two share it evenly, on the
///    500 m grid, the warm-up taking the odd 500 m.
/// 8. **Under 3 km there is no room for all of that.** A threshold or interval
///    session is 500 m easy and then the rest as one block at its own effort,
///    so it does not start hard. Under 1 km, and for every other kind, the
///    session is one block at its own effort.
/// 9. **Rest, strength and a run with no distance have no steps.**

/// How far the steps of a session may total from the session's own distance.
///
/// The warm-up and cool-down are round numbers and the jogs are timed, so the
/// sum is not exact. Deriving can miss by 250 m, half of the 500 m the
/// cool-down is rounded to. The other 50 m is room for arithmetic.
const double stepsToleranceMeters = 300;

/// The easy pace a timed step is measured at when the runner's is not known.
///
/// Six minutes a kilometre. Used only to work out how much ground a jog
/// covers, so that the steps add up. It is never given to a runner as a pace.
const double assumedEasySecondsPerKm = 360;

/// Half the width of the pace range given for a rep.
///
/// The zones in [TrainingPaces] are wide enough to describe a whole session. A
/// rep is short and measured, so it is asked for within 5 seconds a kilometre
/// of the middle of its zone, and never outside the zone.
const double repPaceSpreadSeconds = 5;

const double _grid = 500;
const double _shortestWithWarmUp = 3000;
const double _shortestWithOpener = 1000;
const double _opener = 500;
const double _leastEasy = 1250;
const double _warmUpFloor = 1000;
const double _warmUpCeiling = 3000;

/// The steps of a [kind] session of [distanceMeters], by the rules above.
///
/// [paces] is null for a runner with nothing to derive a pace from (see
/// [pacesFor]). The steps are still there, each with its effort and no range.
List<SessionStep> deriveSteps({
  required SessionKind kind,
  required double distanceMeters,
  TrainingPaces? paces,
}) {
  if (!kind.isRun || !distanceMeters.isFinite || distanceMeters <= 0) {
    return const <SessionStep>[];
  }
  final wholeSession = <SessionStep>[
    SingleStep.distance(
      role: StepRole.steady,
      meters: distanceMeters,
      effort: kind,
      pace: _paceFor(kind, paces, distanceMeters),
    ),
  ];
  if (distanceMeters < _shortestWithWarmUp) {
    final startsHard =
        kind == SessionKind.threshold || kind == SessionKind.interval;
    if (!startsHard || distanceMeters < _shortestWithOpener) {
      return wholeSession;
    }
    final rest = distanceMeters - _opener;
    return <SessionStep>[
      _easyStep(StepRole.warmUp, _opener, paces),
      SingleStep.distance(
        role: StepRole.work,
        meters: rest,
        effort: kind,
        pace: _paceFor(kind, paces, rest),
      ),
    ];
  }

  switch (kind) {
    case SessionKind.rest:
    case SessionKind.strength:
    case SessionKind.recovery:
    case SessionKind.easy:
    case SessionKind.long:
    case SessionKind.timeTrial:
      return wholeSession;
    case SessionKind.marathonPace:
      return _unbroken(
        kind,
        distanceMeters,
        work: math.min(distanceMeters * 0.6, 20000),
        paces: paces,
      );
    case SessionKind.threshold:
      final work = math.min(distanceMeters * 0.5, 8000.0);
      return _repeated(
        kind,
        distanceMeters,
        work: work,
        rep: work < 6000
            ? (meters: 1000, jogSeconds: 90)
            : (meters: 2000, jogSeconds: 120),
        paces: paces,
      );
    case SessionKind.interval:
      final work = math.min(distanceMeters * 0.4, 5000.0);
      return _repeated(
        kind,
        distanceMeters,
        work: work,
        rep: switch (work) {
          < 2400 => (meters: 400, jogSeconds: 90),
          < 5000 => (meters: 800, jogSeconds: 120),
          _ => (meters: 1000, jogSeconds: 150),
        },
        paces: paces,
      );
  }
}

/// [session] with its steps worked out, and nothing else about it changed.
PlannedSession withDerivedSteps(PlannedSession session, TrainingPaces? paces) =>
    PlannedSession(
      weekday: session.weekday,
      kind: session.kind,
      distanceMeters: session.distanceMeters,
      label: session.label,
      steps: deriveSteps(
        kind: session.kind,
        distanceMeters: session.distanceMeters,
        paces: paces,
      ),
    );

/// [week] with the steps of every session worked out: what a week the model
/// wrote needs once it has been accepted.
TrainingWeek weekWithDerivedSteps(TrainingWeek week, TrainingPaces? paces) =>
    TrainingWeek(
      skeletonIndex: week.skeletonIndex,
      provisional: week.provisional,
      sessions: <PlannedSession>[
        for (final s in week.sessions) withDerivedSteps(s, paces),
      ],
    );

/// One step as it is run, and which rep it belongs to.
///
/// [rep] and [of] are "rep 3 of 4". Both are null outside a repeat.
typedef RunStep = ({SingleStep step, int? rep, int? of});

/// [steps] in the order they are run, with every repeat written out.
List<RunStep> expandSteps(List<SessionStep> steps) => <RunStep>[
  for (final s in steps)
    ...switch (s) {
      SingleStep() => <RunStep>[(step: s, rep: null, of: null)],
      RepeatStep() => <RunStep>[
        for (var i = 1; i <= s.count; i++) ...<RunStep>[
          (step: s.work, rep: i, of: s.count),
          (step: s.recovery, rep: i, of: s.count),
        ],
      ],
    },
];

/// How far [steps] come to, with timed steps at what they were counted as when
/// they were derived ([SingleStep.estimatedMeters]).
double estimatedStepsMeters(List<SessionStep> steps) {
  var total = 0.0;
  for (final s in steps) {
    total += switch (s) {
      SingleStep() => s.countedMeters,
      RepeatStep() =>
        s.count * (s.work.countedMeters + s.recovery.countedMeters),
    };
  }
  return total;
}

/// The ground a jog of [time] covers, at the runner's easy pace.
double _jogMeters(Duration time, TrainingPaces? paces) =>
    time.inMilliseconds /
    (paces?.easy.secondsPerKilometer ?? assumedEasySecondsPerKm);

/// Rules 4 to 7: warm-up, reps with a jog after each, cool-down.
List<SessionStep> _repeated(
  SessionKind kind,
  double distance, {
  required double work,
  required ({double meters, int jogSeconds}) rep,
  required TrainingPaces? paces,
}) {
  final jog = Duration(seconds: rep.jogSeconds);
  final jogMeters = _jogMeters(jog, paces);
  final each = rep.meters + jogMeters;
  var count = _whole(work / rep.meters);
  while (count >= 2 && distance - count * each < _leastEasy) {
    count--;
  }
  if (count < 2) return _unbroken(kind, distance, work: work, paces: paces);

  return _between(
    distance - count * each,
    RepeatStep(
      count: count,
      work: SingleStep.distance(
        role: StepRole.work,
        meters: rep.meters,
        effort: kind,
        pace: _repPace(kind, paces),
      ),
      recovery: SingleStep.time(
        role: StepRole.recovery,
        duration: jog,
        estimatedMeters: jogMeters,
        effort: SessionKind.recovery,
        pace: _paceFor(SessionKind.recovery, paces, distance),
      ),
    ),
    paces,
  );
}

/// Rule 3, and what a repeat falls back to when fewer than two reps fit.
List<SessionStep> _unbroken(
  SessionKind kind,
  double distance, {
  required double work,
  required TrainingPaces? paces,
}) {
  final meters = math.max(_grid, _whole(work / _grid) * _grid);
  return _between(
    distance - meters,
    SingleStep.distance(
      role: StepRole.work,
      meters: meters,
      effort: kind,
      pace: _paceFor(kind, paces, meters),
    ),
    paces,
  );
}

/// Rule 7: [middle], with [easyMeters] shared between the two ends of it.
List<SessionStep> _between(
  double easyMeters,
  SessionStep middle,
  TrainingPaces? paces,
) {
  final double warmUp;
  final double coolDown;
  if (easyMeters > 2 * _warmUpCeiling) {
    final halfKilometres = (easyMeters / _grid).round();
    coolDown = (halfKilometres ~/ 2) * _grid;
    warmUp = halfKilometres * _grid - coolDown;
  } else {
    warmUp = _toGrid(easyMeters * 2 / 3).clamp(_warmUpFloor, _warmUpCeiling);
    coolDown = math.max(_grid, _toGrid(easyMeters - warmUp));
  }
  return <SessionStep>[
    _easyStep(StepRole.warmUp, warmUp, paces),
    middle,
    _easyStep(StepRole.coolDown, coolDown, paces),
  ];
}

SingleStep _easyStep(StepRole role, double meters, TrainingPaces? paces) =>
    SingleStep.distance(
      role: role,
      meters: meters,
      effort: SessionKind.easy,
      pace: paces?.easyBand,
    );

double _toGrid(double meters) => (meters / _grid).round() * _grid;

/// Whole ones in [ratio], forgiving the last digit of a double: 60% of 5 km is
/// six halves of a kilometre, not five.
int _whole(double ratio) => (ratio + 1e-9).floor();

/// The range for a block of [kind]: the zone the rest of the app uses for it.
///
/// A time trial is the exception. Its zone is the interval one, which is right
/// for 5 km and faster than anybody could hold for 15, so it is predicted for
/// its own distance from the same threshold with [riegelPredict].
PaceBand? _paceFor(SessionKind kind, TrainingPaces? paces, double meters) {
  if (paces == null) return null;
  if (kind != SessionKind.timeTrial) return bandFor(kind, paces);
  const hour = Duration(hours: 1);
  final inAnHour = Distance.kilometers(3600 / paces.thresholdSecondsPerKm);
  final distance = Distance.meters(meters);
  final predicted = Pace.from(
    distance,
    riegelPredict(inAnHour, hour, distance),
  ).secondsPerKilometer;
  return PaceBand(
    slow: Pace.secondsPerKilometer(predicted + repPaceSpreadSeconds),
    fast: Pace.secondsPerKilometer(predicted - repPaceSpreadSeconds),
  );
}

/// The range for one rep of [kind]: see [repPaceSpreadSeconds].
PaceBand? _repPace(SessionKind kind, TrainingPaces? paces) {
  if (paces == null) return null;
  final zone = bandFor(kind, paces)!;
  final middle =
      (kind == SessionKind.interval ? paces.interval : paces.threshold)
          .secondsPerKilometer;
  return PaceBand(
    slow: Pace.secondsPerKilometer(
      math.min(middle + repPaceSpreadSeconds, zone.slow.secondsPerKilometer),
    ),
    fast: Pace.secondsPerKilometer(
      math.max(middle - repPaceSpreadSeconds, zone.fast.secondsPerKilometer),
    ),
  );
}
