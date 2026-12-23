import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/shown_splits.dart';
import 'package:mgk_run/src/features/recording/presentation/step_follower.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_run/src/features/voice/domain/run_cues.dart';
import 'package:mgk_units/mgk_units.dart';

PaceBand _band(int fast, int slow) => PaceBand(
  fast: Pace.secondsPerKilometer(fast.toDouble()),
  slow: Pace.secondsPerKilometer(slow.toDouble()),
);

/// A run of so many seconds at one pace throughout, asked about every second.
/// Gives back each line with the second it came at.
List<(int, String)> _ran(
  RunCues cues, {
  required int seconds,
  int secondsPerKm = 300,
  UnitSystem unit = UnitSystem.metric,
  StepFollower? steps,
  PaceBand? band,
  bool capped = false,
  int? Function(int second)? paceAt,
}) {
  final List<(int, String)> said = <(int, String)>[];
  final double each = splitMetersFor(unit);
  for (int s = 1; s <= seconds; s++) {
    final double meters = s * 1000 / secondsPerKm;
    final Duration at = Duration(seconds: s);
    steps?.update(meters, at);
    final int? pace = paceAt == null ? secondsPerKm : paceAt(s);
    final int whole = (meters + 0.001) ~/ each;
    final String? line = cues.next(
      CueMoment(
        elapsed: at,
        meters: meters,
        step: steps?.current,
        stepIndex: steps?.index ?? 0,
        leftMeters: steps?.leftMeters,
        leftTime: steps?.leftTime,
        splits: <RunSplit>[
          for (int i = 1; i <= whole; i++)
            RunSplit(
              index: i,
              distanceMeters: each,
              duration: Duration(milliseconds: (each * secondsPerKm).round()),
            ),
          RunSplit(
            index: whole + 1,
            distanceMeters: meters - whole * each,
            duration: Duration.zero,
          ),
        ],
        pace: pace == null ? null : Pace.secondsPerKilometer(pace.toDouble()),
        band: steps == null ? band : steps.current?.step.pace,
        capped: capped,
      ),
    );
    if (line != null) said.add((s, line));
  }
  return said;
}

StepFollower _reps({PaceBand? pace}) => StepFollower(<SessionStep>[
  const SingleStep.distance(
    role: StepRole.warmUp,
    meters: 1000,
    effort: SessionKind.easy,
  ),
  RepeatStep(
    count: 2,
    work: SingleStep.distance(
      role: StepRole.work,
      meters: 1000,
      effort: SessionKind.threshold,
      pace: pace,
    ),
    recovery: const SingleStep.time(
      role: StepRole.recovery,
      duration: Duration(seconds: 90),
      estimatedMeters: 300,
      effort: SessionKind.recovery,
    ),
  ),
  const SingleStep.distance(
    role: StepRole.coolDown,
    meters: 500,
    effort: SessionKind.easy,
  ),
]);

void main() {
  const UnitSystem km = UnitSystem.metric;

  test('a session of reps, start to finish, and nothing between', () {
    expect(
      _ran(
        RunCues(unit: km, stepped: true),
        seconds: 1500,
        steps: _reps(pace: _band(295, 305)),
      ),
      <(int, String)>[
        (1, 'Warm up. One kilometre. Easy.'),
        (
          300,
          'Rep one of two. One kilometre. '
              'Hold four fifty five to five oh five.',
        ),
        (570, 'One hundred metres left.'),
        (600, 'Jog. Ninety seconds. Very easy.'),
        (680, 'Ten seconds.'),
        (
          690,
          'Rep two of two. One kilometre. '
              'Hold four fifty five to five oh five.',
        ),
        (960, 'One hundred metres left.'),
        (990, 'Jog. Ninety seconds. Very easy.'),
        (1070, 'Ten seconds.'),
        (1080, 'Cool down. Five hundred metres. Easy.'),
        (1230, 'Session done.'),
      ],
    );
  });

  test('a skip says the next step, and going back says that', () {
    final StepFollower steps = _reps();
    final RunCues cues = RunCues(unit: km, stepped: true);
    CueMoment at(int s) => CueMoment(
      elapsed: Duration(seconds: s),
      meters: s * 3.0,
      step: steps.current,
      stepIndex: steps.index,
      leftMeters: steps.leftMeters,
      leftTime: steps.leftTime,
    );
    steps.update(3, const Duration(seconds: 1));
    expect(cues.next(at(1)), startsWith('Warm up.'));
    steps.skip(90, const Duration(seconds: 30));
    expect(cues.next(at(30)), 'Rep one of two. One kilometre.');
    steps.unskip();
    expect(cues.wentBack(at(32)), 'Back to the warm up.');
    expect(cues.next(at(33)), isNull);
  });

  group('the pace', () {
    RunCues steady() =>
        RunCues(unit: km, sessionName: 'Threshold run', sessionMeters: 50000);
    List<int> paceLines(List<(int, String)> said, String line) => <int>[
      for (final (int at, String what) in said)
        if (what == line) at,
    ];

    test('is mentioned after a while, and then left alone for a while', () {
      final List<(int, String)> said = _ran(
        steady(),
        seconds: 290,
        band: _band(295, 305),
        paceAt: (_) => 280,
      );
      expect(paceLines(said, CueWords.easeOff), <int>[21, 141, 261]);
      expect(paceLines(said, CueWords.pickUp), isEmpty);
    });

    test('too slow is said the other way', () {
      final List<(int, String)> said = _ran(
        steady(),
        seconds: 60,
        band: _band(295, 305),
        paceAt: (_) => 330,
      );
      expect(paceLines(said, CueWords.pickUp), <int>[21]);
    });

    test('and not on a day with only a fast end', () {
      expect(
        _ran(
          steady(),
          seconds: 200,
          band: _band(295, 305),
          capped: true,
          paceAt: (_) => 400,
        ),
        hasLength(1),
      );
    });

    test('a wobble is not mentioned, nor a pace just outside', () {
      for (final int? Function(int) pace in <int? Function(int)>[
        (s) => s % 19 == 0 ? 300 : 280,
        (_) => 306,
        (s) => null,
      ]) {
        expect(
          _ran(steady(), seconds: 250, band: _band(295, 305), paceAt: pace),
          hasLength(1),
        );
      }
    });

    test('nothing is said of it in a jog, or before a step has run', () {
      final StepFollower steps = _reps(pace: _band(295, 305));
      final List<(int, String)> said = _ran(
        RunCues(unit: km, stepped: true),
        seconds: 1500,
        steps: steps,
        // Judged from 30 seconds into a step, as the screen has it.
        paceAt: (s) => steps.inStep < const Duration(seconds: 30) ? null : 250,
      );
      // 30 seconds the screen holds back, and 20 of being too fast.
      expect(paceLines(said, CueWords.easeOff), <int>[
        350, 470, 590, 740, 860, 980, //
      ]);
    });

    test('it waits until a line has been heard', () {
      final List<(int, String)> said = _ran(
        RunCues(unit: km, sessionName: 'Easy run', sessionMeters: 50000),
        seconds: 330,
        band: _band(295, 305),
        // Outside from 285, so ready at 305: five seconds after a kilometre.
        paceAt: (s) => s < 285 ? 300 : 250,
      );
      expect(said.skip(1), <(int, String)>[
        (300, 'One kilometre. Five minutes a kilometre.'),
        (310, 'Ease off.'),
      ]);
    });
  });

  test('a free run says each kilometre and no more', () {
    expect(
      _ran(RunCues(unit: km), seconds: 700, secondsPerKm: 320),
      <(int, String)>[
        (320, 'One kilometre. Five twenty a kilometre.'),
        (640, 'Two kilometres. Five twenty a kilometre.'),
      ],
    );
  });

  test('and each mile in miles', () {
    expect(
      _ran(
        RunCues(unit: UnitSystem.imperial),
        seconds: 1000,
        unit: UnitSystem.imperial,
      ),
      <(int, String)>[
        (483, 'One mile. Eight oh three a mile.'),
        (966, 'Two miles. Eight oh three a mile.'),
      ],
    );
  });

  test(
    'one steady run says what it is, each kilometre, and that it is done',
    () {
      expect(
        _ran(
          RunCues(unit: km, sessionName: 'Easy run', sessionMeters: 2000),
          seconds: 1000,
          band: _band(290, 340),
          capped: true,
        ),
        <(int, String)>[
          (1, 'Easy run. Two kilometres. No faster than four fifty.'),
          (300, 'One kilometre. Five minutes a kilometre.'),
          (600, 'Two kilometres. Five minutes a kilometre. Session done.'),
          (900, 'Three kilometres. Five minutes a kilometre.'),
        ],
      );
    },
  );

  test('a race says what it is on for now and then', () {
    List<int> marks(double race, int seconds) => <int>[
      for (final (int at, String line) in _ran(
        RunCues(unit: km, raceMeters: race),
        seconds: seconds,
      ))
        if (line.contains('On for')) at ~/ 300,
    ];
    expect(marks(5000, 1500), <int>[2, 4]);
    expect(marks(10000, 3000), <int>[2, 4, 6, 8]);
    expect(marks(21097.5, 6330), <int>[5, 10, 15, 20]);
    expect(
      _ran(RunCues(unit: km, raceMeters: 5000), seconds: 600).last.$2,
      'Two kilometres. Five minutes a kilometre. On for twenty five minutes.',
    );
  });
}
