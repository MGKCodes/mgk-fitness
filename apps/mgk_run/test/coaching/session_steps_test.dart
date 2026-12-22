import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';

/// Threshold at 4:50 a kilometre, the runner the design is drawn for.
const _paces = TrainingPaces(thresholdSecondsPerKm: 290);

/// Steps as short text, so a whole session reads as one line in a test.
String _say(List<SessionStep> steps) => steps
    .map(
      (s) => switch (s) {
        SingleStep() => _saySingle(s),
        RepeatStep() =>
          '${s.count} x (${_saySingle(s.work)}, ${_saySingle(s.recovery)})',
      },
    )
    .join('; ');

String _saySingle(SingleStep s) {
  final size = s.duration == null
      ? '${s.distanceMeters!.toStringAsFixed(0)} m'
      : '${s.duration!.inSeconds} s';
  return '${s.role.name} $size ${s.effort.name}';
}

List<SessionStep> _derive(
  SessionKind kind,
  double km, [
  TrainingPaces? paces = _paces,
]) => deriveSteps(kind: kind, distanceMeters: km * 1000, paces: paces);

RunnerProfile _profile({
  DateTime? eventDate,
  List<PlanCommitment> commitments = const <PlanCommitment>[],
  double? goal = 21097.5,
}) => RunnerProfile(
  goalDistanceMeters: goal,
  eventDate: eventDate,
  currentWeeklyMeters: 40000,
  longestRecentMeters: 14000,
  daysPerWeek: 5,
  availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
  commitments: commitments,
  strengthDaysPerWeek: 1,
  timeTrialDistanceMeters: 5000,
  timeTrialDuration: const Duration(minutes: 23),
);

const _slot = SkeletonWeek(
  index: 1,
  phase: Phase.build,
  volumeMeters: 40000,
  longRunMeters: 14000,
);

/// A one-session week holding [steps], and what the validator says about it.
ValidationResult _judge(
  List<SessionStep> steps, {
  SessionKind kind = SessionKind.threshold,
  double meters = 8000,
}) => validateWeek(
  TrainingWeek(
    skeletonIndex: 1,
    sessions: <PlannedSession>[
      PlannedSession(
        weekday: 2,
        kind: kind,
        distanceMeters: meters,
        steps: steps,
      ),
    ],
  ),
  _slot,
  _profile(),
  rules: const PlanRules.adaptation(),
);

List<String> _stepCodes(ValidationResult r) => <String>[
  for (final v in r.violations)
    if (v.code.startsWith('step')) v.code,
];

SingleStep _m(StepRole role, double meters, {PaceBand? pace}) =>
    SingleStep.distance(
      role: role,
      meters: meters,
      effort: role == StepRole.work ? SessionKind.threshold : SessionKind.easy,
      pace: pace,
    );

const _jog = SingleStep.time(
  role: StepRole.recovery,
  duration: Duration(seconds: 90),
  estimatedMeters: 240,
  effort: SessionKind.recovery,
);

void main() {
  group('the worked example: threshold, 8 km, threshold pace 4:50', () {
    final steps = _derive(SessionKind.threshold, 8);

    test('is 2 km easy, 4 x 1 km with 90 second jogs, 1 km easy', () {
      expect(
        _say(steps),
        'warmUp 2000 m easy; '
        '4 x (work 1000 m threshold, recovery 90 s recovery); '
        'coolDown 1000 m easy',
      );
    });

    test('asks for the reps at 4:45 to 4:55', () {
      final band = (steps[1] as RepeatStep).work.pace!;
      expect(band.fast.secondsPerKilometer, closeTo(285, 0.001));
      expect(band.slow.secondsPerKilometer, closeTo(295, 0.001));
    });

    test('the jogs make up the last kilometre', () {
      expect(estimatedStepsMeters(steps), closeTo(8000, stepsToleranceMeters));
    });

    test('reads out as rep 3 of 4', () {
      final run = expandSteps(steps);
      expect(run, hasLength(10));
      expect(run.first.rep, isNull);
      expect((run[5].rep, run[5].of), (3, 4));
      expect(run[5].step.role, StepRole.work);
      expect((run[6].rep, run[6].of), (3, 4));
      expect(run[6].step.role, StepRole.recovery);
      expect(run.last.of, isNull);
    });
  });

  group('what each kind becomes', () {
    const cases = <(SessionKind, double, String)>[
      (SessionKind.recovery, 5, 'steady 5000 m recovery'),
      (SessionKind.easy, 5, 'steady 5000 m easy'),
      (SessionKind.long, 16, 'steady 16000 m long'),
      (
        SessionKind.marathonPace,
        5,
        'warmUp 1500 m easy; work 3000 m marathonPace; coolDown 500 m easy',
      ),
      (
        SessionKind.marathonPace,
        8,
        'warmUp 2500 m easy; work 4500 m marathonPace; coolDown 1000 m easy',
      ),
      (
        SessionKind.marathonPace,
        16,
        'warmUp 3500 m easy; work 9500 m marathonPace; coolDown 3000 m easy',
      ),
      (
        SessionKind.threshold,
        5,
        'warmUp 1500 m easy; '
            '2 x (work 1000 m threshold, recovery 90 s recovery); '
            'coolDown 1000 m easy',
      ),
      (
        SessionKind.threshold,
        16,
        'warmUp 3500 m easy; '
            '4 x (work 2000 m threshold, recovery 120 s recovery); '
            'coolDown 3000 m easy',
      ),
      (
        SessionKind.interval,
        5,
        'warmUp 1000 m easy; '
            '5 x (work 400 m interval, recovery 90 s recovery); '
            'coolDown 1000 m easy',
      ),
      (
        SessionKind.interval,
        8,
        'warmUp 2500 m easy; '
            '4 x (work 800 m interval, recovery 120 s recovery); '
            'coolDown 1000 m easy',
      ),
      (
        SessionKind.interval,
        16,
        'warmUp 4500 m easy; '
            '5 x (work 1000 m interval, recovery 150 s recovery); '
            'coolDown 4500 m easy',
      ),
      (
        SessionKind.interval,
        30,
        'warmUp 11500 m easy; '
            '5 x (work 1000 m interval, recovery 150 s recovery); '
            'coolDown 11500 m easy',
      ),
      (SessionKind.timeTrial, 5, 'steady 5000 m timeTrial'),
      (SessionKind.rest, 0, ''),
      (SessionKind.strength, 0, ''),
    ];
    for (final (kind, km, said) in cases) {
      test('${kind.name}, $km km', () => expect(_say(_derive(kind, km)), said));
    }

    test('a short hard session opens with 500 m easy', () {
      expect(
        _say(_derive(SessionKind.threshold, 2)),
        'warmUp 500 m easy; work 1500 m threshold',
      );
      expect(
        _say(_derive(SessionKind.interval, 2.9)),
        'warmUp 500 m easy; work 2400 m interval',
      );
      expect(
        _say(_derive(SessionKind.interval, 1)),
        'warmUp 500 m easy; work 500 m interval',
      );
    });

    test('under 1 km, or not a hard kind, a short session is one block', () {
      expect(
        _say(_derive(SessionKind.threshold, 0.9)),
        'steady 900 m threshold',
      );
      expect(
        _say(_derive(SessionKind.marathonPace, 2)),
        'steady 2000 m marathonPace',
      );
      expect(_say(_derive(SessionKind.easy, 2)), 'steady 2000 m easy');
      expect(
        _say(_derive(SessionKind.timeTrial, 2)),
        'steady 2000 m timeTrial',
      );
    });

    test('past 6 km of easy running, neither end outgrows the other', () {
      var shared = 0;
      for (final kind in <SessionKind>[
        SessionKind.marathonPace,
        SessionKind.threshold,
        SessionKind.interval,
      ]) {
        for (var m = 3000.0; m <= 42000; m += 100) {
          final steps = deriveSteps(
            kind: kind,
            distanceMeters: m,
            paces: _paces,
          );
          final warm = (steps.first as SingleStep).distanceMeters!;
          final cool = (steps.last as SingleStep).distanceMeters!;
          if (warm + cool <= 6000) continue;
          shared++;
          expect(warm - cool, anyOf(0, 500), reason: '${kind.name} $m');
        }
      }
      expect(shared, greaterThan(0));
    });

    test('one rep is a block of work, not a repeat of one', () {
      expect(
        _say(_derive(SessionKind.threshold, 3)),
        'warmUp 1000 m easy; work 1500 m threshold; coolDown 500 m easy',
      );
    });

    test('a run with no distance has no steps', () {
      for (final kind in SessionKind.values) {
        expect(_derive(kind, 0), isEmpty, reason: kind.name);
        expect(_derive(kind, double.nan), isEmpty, reason: kind.name);
      }
    });
  });

  group('paces', () {
    test('an easy run carries the easy zone the app already uses', () {
      final step = _derive(SessionKind.easy, 5).single as SingleStep;
      expect(step.pace!.fast, _paces.easyBand.fast);
      expect(step.pace!.slow, _paces.easyBand.slow);
    });

    test('a time trial is paced for its own distance', () {
      PaceBand at(double km) =>
          (_derive(SessionKind.timeTrial, km).single as SingleStep).pace!;
      // Threshold is the pace held for an hour, which here is 12.4 km. Shorter
      // than that is faster and longer is slower.
      expect(at(5).slow.secondsPerKilometer, lessThan(290));
      expect(at(16).fast.secondsPerKilometer, greaterThan(287));
    });

    test('a rep range never leaves the zone it came from', () {
      for (final threshold in <double>[150, 200, 290, 420, 600]) {
        final paces = TrainingPaces(thresholdSecondsPerKm: threshold);
        final band = (_derive(SessionKind.threshold, 8, paces)[1] as RepeatStep)
            .work
            .pace!;
        final zone = paces.thresholdBand;
        expect(
          band.fast.secondsPerKilometer,
          greaterThanOrEqualTo(zone.fast.secondsPerKilometer),
        );
        expect(
          band.slow.secondsPerKilometer,
          lessThanOrEqualTo(zone.slow.secondsPerKilometer),
        );
      }
    });

    test('with no known paces the steps are there and the ranges are not', () {
      for (final kind in SessionKind.values.where((k) => k.isRun)) {
        final steps = _derive(kind, 8, null);
        expect(steps, isNotEmpty, reason: kind.name);
        for (final s in expandSteps(steps)) {
          expect(s.step.pace, isNull, reason: kind.name);
        }
      }
      expect(
        _say(_derive(SessionKind.threshold, 8, null)),
        _say(_derive(SessionKind.threshold, 8)),
      );
    });
  });

  test('every kind, every distance, every runner: well formed and adds up', () {
    final distances = <double>[
      for (var m = 100.0; m <= 42000; m += 100) m,
      1609.344,
      4828.032,
      21097.5,
      42195,
    ];
    for (final threshold in <double?>[null, 160, 200, 290, 400, 600]) {
      final paces = threshold == null
          ? null
          : TrainingPaces(thresholdSecondsPerKm: threshold);
      for (final kind in SessionKind.values.where((k) => k.isRun)) {
        for (final meters in distances) {
          final steps = deriveSteps(
            kind: kind,
            distanceMeters: meters,
            paces: paces,
          );
          expect(steps, isNotEmpty);
          expect(
            stepFaults(
              PlannedSession(
                weekday: 1,
                kind: kind,
                distanceMeters: meters,
                steps: steps,
              ),
            ),
            isEmpty,
            reason: '${kind.name} $meters m at $threshold: ${_say(steps)}',
          );
        }
      }
    }
  });

  group('the validator', () {
    final warm = _m(StepRole.warmUp, 2000);
    final cool = _m(StepRole.coolDown, 1000);
    final reps = RepeatStep(
      count: 4,
      work: _m(StepRole.work, 1000),
      recovery: _jog,
    );

    test('passes derived steps, and a session stored without any', () {
      expect(_stepCodes(_judge(<SessionStep>[warm, reps, cool])), isEmpty);
      expect(_stepCodes(_judge(const <SessionStep>[])), isEmpty);
    });

    test('refuses steps that do not add up to the session', () {
      expect(_stepCodes(_judge(<SessionStep>[warm, reps])), <String>[
        'steps_total',
      ]);
      expect(
        _stepCodes(_judge(<SessionStep>[warm, reps, cool], meters: 12000)),
        <String>['steps_total'],
      );
    });

    test('refuses steps out of order', () {
      final wrong = <List<SessionStep>>[
        <SessionStep>[reps, warm, cool],
        <SessionStep>[cool, reps, warm],
        <SessionStep>[warm, cool],
        <SessionStep>[warm, warm, reps, cool],
        <SessionStep>[warm, _jog, reps, cool],
        <SessionStep>[warm, _m(StepRole.steady, 5000), cool],
        <SessionStep>[
          warm,
          RepeatStep(count: 4, work: _jog, recovery: _m(StepRole.work, 1000)),
          cool,
        ],
      ];
      for (final steps in wrong) {
        expect(
          _stepCodes(_judge(steps)),
          contains('step_order'),
          reason: _say(steps),
        );
      }
    });

    test('refuses a step with nothing in it', () {
      final wrong = <SessionStep>[
        _m(StepRole.work, 0),
        _m(StepRole.work, -1000),
        _m(StepRole.work, double.nan),
        const SingleStep.time(
          role: StepRole.work,
          duration: Duration.zero,
          estimatedMeters: 240,
          effort: SessionKind.threshold,
        ),
        const SingleStep.time(
          role: StepRole.work,
          duration: Duration(minutes: 20),
          estimatedMeters: double.nan,
          effort: SessionKind.threshold,
        ),
        RepeatStep(count: 1, work: _m(StepRole.work, 1000), recovery: _jog),
        const SingleStep.distance(
          role: StepRole.work,
          meters: 5000,
          effort: SessionKind.rest,
        ),
      ];
      for (final step in wrong) {
        expect(
          _stepCodes(_judge(<SessionStep>[warm, step, cool])),
          contains('step_malformed'),
          reason: _say(<SessionStep>[step]),
        );
      }
    });

    test('refuses a pace range the wrong way round', () {
      final backwards = PaceBand(
        slow: _paces.thresholdBand.fast,
        fast: _paces.thresholdBand.slow,
      );
      expect(
        _stepCodes(
          _judge(<SessionStep>[
            warm,
            _m(StepRole.work, 5000, pace: backwards),
            cool,
          ]),
        ),
        <String>['step_malformed'],
      );
    });

    test('refuses steps that belong to another kind of session', () {
      SingleStep block(SessionKind effort, double meters) =>
          SingleStep.distance(
            role: StepRole.steady,
            meters: meters,
            effort: effort,
          );
      final easyJog = RepeatStep(
        count: 4,
        work: _m(StepRole.work, 1000),
        recovery: const SingleStep.time(
          role: StepRole.recovery,
          duration: Duration(seconds: 90),
          estimatedMeters: 240,
          effort: SessionKind.threshold,
        ),
      );
      final wrong = <(SessionKind, List<SessionStep>)>[
        (SessionKind.easy, _derive(SessionKind.interval, 8)),
        (SessionKind.long, _derive(SessionKind.threshold, 8)),
        (SessionKind.timeTrial, _derive(SessionKind.threshold, 8)),
        (SessionKind.interval, _derive(SessionKind.threshold, 8)),
        (SessionKind.threshold, _derive(SessionKind.marathonPace, 8)),
        (SessionKind.easy, <SessionStep>[block(SessionKind.recovery, 8000)]),
        (SessionKind.threshold, <SessionStep>[block(SessionKind.easy, 8000)]),
        (SessionKind.threshold, <SessionStep>[warm, easyJog, cool]),
        (
          SessionKind.threshold,
          <SessionStep>[
            const SingleStep.distance(
              role: StepRole.warmUp,
              meters: 2000,
              effort: SessionKind.threshold,
            ),
            reps,
            cool,
          ],
        ),
      ];
      for (final (kind, steps) in wrong) {
        expect(
          _stepCodes(_judge(steps, kind: kind)),
          <String>['step_kind'],
          reason: '${kind.name}: ${_say(steps)}',
        );
      }
    });

    test('a day stored at old paces still passes at new ones', () {
      // From the review of P1. Measured at the paces of the day they were
      // checked, both of these came out more than 300 m wrong.
      const at450 = TrainingPaces(thresholdSecondsPerKm: 290);
      final cases = <(SessionKind, double, TrainingPaces?, int)>[
        (SessionKind.interval, 12, at450, 275),
        (SessionKind.threshold, 10, null, 240),
      ];
      for (final (kind, km, derivedAt, checkedAt) in cases) {
        final session = PlannedSession(
          weekday: 2,
          kind: kind,
          distanceMeters: km * 1000,
          steps: _derive(kind, km, derivedAt),
        );
        // An hour at threshold is the race that gives exactly that threshold.
        final profile = _profile().copyWith(
          timeTrialDistanceMeters: 3600 / checkedAt * 1000,
          timeTrialDuration: const Duration(hours: 1),
        );
        expect(
          pacesFor(profile)!.thresholdSecondsPerKm,
          closeTo(checkedAt, 0.01),
        );
        final result = validateWeek(
          TrainingWeek(skeletonIndex: 1, sessions: <PlannedSession>[session]),
          _slot,
          profile,
          rules: const PlanRules.adaptation(),
        );
        expect(_stepCodes(result), isEmpty, reason: kind.name);
      }
    });

    test('refuses steps on a day that is not a run', () {
      expect(
        _stepCodes(
          _judge(<SessionStep>[cool], kind: SessionKind.strength, meters: 0),
        ),
        <String>['steps_without_a_run'],
      );
    });
  });

  group('the weeks Dart builds carry them', () {
    void expectStepped(TrainingWeek week) {
      expect(week.runs, isNotEmpty);
      for (final s in week.sessions) {
        expect(s.steps.isNotEmpty, s.kind.isRun, reason: s.kind.name);
      }
    }

    test('an ordinary week, and it still validates', () {
      final week = buildFallbackWeek(_slot, _profile());
      expectStepped(week);
      expect(week.runs.any((s) => s.kind == SessionKind.threshold), isTrue);
      final result = validateWeek(week, _slot, _profile());
      expect(result.isValid, isTrue, reason: result.violations.toString());
    });

    test('a parkrun keeps its name and is all race', () {
      final week = buildFallbackWeek(
        _slot,
        _profile(
          goal: null,
          commitments: const <PlanCommitment>[
            PlanCommitment(
              weekday: 6,
              distanceMeters: 5000,
              label: 'parkrun',
              timed: true,
            ),
          ],
        ),
      );
      expectStepped(week);
      final parkrun = week.runOn(6)!;
      expect(parkrun.label, 'parkrun');
      expect(_say(parkrun.steps), 'steady 5000 m timeTrial');
    });

    test('race day has no session, and so no steps', () {
      final week = buildRaceWeek(
        _slot,
        _profile(eventDate: DateTime(2026, 12, 6)),
        raceWeekday: 7,
      );
      expectStepped(week);
      expect(week.sessionOn(7), isNull);
    });

    test('a time trial of nothing is no time trial, and nothing throws', () {
      final zeros = <RunnerProfile>[
        _profile().copyWith(timeTrialDistanceMeters: 0),
        _profile().copyWith(timeTrialDuration: Duration.zero),
      ];
      for (final profile in zeros) {
        expect(pacesFor(profile), isNull);
        final week = buildFallbackWeek(_slot, profile);
        expectStepped(week);
        for (final s in week.runs) {
          for (final step in expandSteps(s.steps)) {
            expect(step.step.pace, isNull);
          }
        }
        expect(validateWeek(week, _slot, profile).isValid, isTrue);
      }
    });

    test('adding steps changes nothing else', () {
      const before = PlannedSession(
        weekday: 3,
        kind: SessionKind.interval,
        distanceMeters: 8000,
        label: 'club night',
      );
      final after = withDerivedSteps(before, _paces);
      expect(after.weekday, 3);
      expect(after.kind, SessionKind.interval);
      expect(after.distanceMeters, 8000);
      expect(after.label, 'club night');
      expect(before.steps, isEmpty);
      expect(after.steps, isNotEmpty);
    });
  });
}
