import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/domain/progression.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_units/mgk_units.dart';

const lift = 'Dumbbell Incline Bench Press';
final DateTime now = DateTime(2026, 12, 21, 18);

SessionSet _set(
  double kg,
  int reps, {
  SetType type = SetType.working,
  bool done = true,
  int? seconds,
}) => SessionSet(
  id: 's',
  setNumber: 1,
  reps: reps,
  weightKg: kg,
  isCompleted: done,
  setType: type,
  durationS: seconds,
);

/// A session [daysAgo] days before [now], as `kg x reps` pairs.
Session _did(
  int daysAgo,
  List<(double, int)> sets, {
  String name = lift,
  bool inProgress = false,
  SessionFeel? feel,
}) {
  final on = now.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo-$name',
    name: 'Push',
    startedAt: on,
    endedAt: inProgress ? null : on.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e',
        name: name,
        orderIndex: 0,
        sets: <SessionSet>[for (final (kg, reps) in sets) _set(kg, reps)],
      ),
    ],
    feel: feel,
  );
}

NextSets _next(
  List<Session> log, {
  int sets = 3,
  int? repTarget = 10,
  String? equipment = 'Dumbbell',
  MassUnit unit = MassUnit.kilograms,
}) => Progression.next(
  movement: lift,
  sets: sets,
  repTarget: repTarget,
  log: log,
  now: now,
  equipment: equipment,
  unit: unit,
);

void main() {
  group('reps first, then weight', () {
    test('every set at the target earns the next step', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.up);
      expect(next.weight!.kilograms, 32);
      expect(next.sets, hasLength(3));
      expect(next.sets.every((s) => s.weightKg == 32 && s.reps == 10), isTrue);
      expect(
        next.reason(MassUnit.kilograms),
        'Up to 32 kg. You got all 3 sets of 10 at 30 kg.',
      );
    });

    test('a set that fell short holds the weight, and is not handed back', () {
      // What a saved workout did with this: 30 x 10, 30 x 10, 30 x 4 again,
      // set for set, for as long as the third set kept failing.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (30, 10), (30, 4)]),
      ]);
      expect(next.call, ProgressionCall.hold);
      expect(next.sets.every((s) => s.weightKg == 30 && s.reps == 10), isTrue);
      expect(
        next.reason(MassUnit.kilograms),
        '30 kg again. All 3 sets of 10 moves it up.',
      );
    });

    test('heavier for fewer reps is not progress', () {
      // What a plan did with this: 32 x 6 beats 30 x 10, so add again.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(32, 6), (32, 5), (32, 5)]),
        _did(6, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.hold);
      expect(next.weight!.kilograms, 32);
    });

    test('fewer sets than the workout asks for do not earn it', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.hold);
    });

    test('with no rep target, the best set last time is the target', () {
      final log = <Session>[
        _did(3, <(double, int)>[(30, 9), (30, 8), (30, 6)]),
      ];
      final next = _next(log, repTarget: null);
      expect(next.call, ProgressionCall.hold);
      expect(next.target, 9);
      expect(next.sets.every((s) => s.reps == 9), isTrue);
    });
  });

  group('the working weight', () {
    test('is the one most sets were done at, not the heaviest tried', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(68, 12), (75, 6), (68, 8)]),
      ], equipment: 'Machine');
      expect(next.call, ProgressionCall.hold);
      expect(next.weight!.kilograms, 68);
    });

    test('a lighter opener does not become the first set for ever', () {
      final next = _next(
        <Session>[
          _did(3, <(double, int)>[(100, 10), (120, 10), (120, 10), (120, 10)]),
        ],
        sets: 4,
        equipment: 'Cable',
      );
      // Three at 120 of the four asked for.
      expect(next.call, ProgressionCall.hold);
      expect(next.sets.every((s) => s.weightKg == 120), isTrue);
    });

    test('a pyramid opens at its middle weight', () {
      // 80, 85, 90: no weight was done twice. The heaviest would ask for
      // every set at a weight done once, for five.
      final next = _next(
        <Session>[
          _did(3, <(double, int)>[(80, 8), (85, 6), (90, 5)]),
        ],
        repTarget: 6,
        equipment: 'Barbell',
      );
      expect(next.call, ProgressionCall.hold);
      expect(next.sets.every((s) => s.weightKg == 85 && s.reps == 6), isTrue);
    });

    test('of two weights done as often, the lower', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (30, 10), (32, 8), (32, 7)]),
      ], sets: 4);
      expect(next.weight!.kilograms, 30);
    });

    test('a heavier set that reached the target counts toward it', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (32, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.up);
    });
  });

  group('the size of a step', () {
    test('is the next weight they have used, when there is one in reach', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 12), (30, 12), (30, 12)]),
        _did(40, <(double, int)>[(35, 8), (35, 8), (35, 7)]),
      ], equipment: 'Barbell');
      expect(next.weight!.kilograms, 35);
    });

    test('on a stack, is the step they last took', () {
      // 45, 49, 54, 59: ten-pound plates, typed as the kilograms on the pin.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(59, 12), (59, 12), (59, 12)]),
        _did(6, <(double, int)>[(54, 12), (54, 12), (54, 12)]),
        _did(9, <(double, int)>[(49, 12), (49, 12), (49, 12)]),
      ], equipment: 'Cable');
      expect(next.weight!.kilograms, 64);
    });

    test('on dumbbells, a skipped pair does not widen the step', () {
      // 26 then 30 is somebody skipping the 28s, not a rack that goes in fours.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 12), (30, 12), (30, 12)]),
        _did(6, <(double, int)>[(26, 12), (26, 12), (26, 12)]),
      ]);
      expect(next.weight!.kilograms, 32);
    });

    test('a weight far off is another machine, not the next rung', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(40, 12), (40, 12), (40, 12)]),
        _did(6, <(double, int)>[(110, 12)]),
      ], equipment: 'Machine');
      expect(next.weight!.kilograms, 45);
    });

    test('with one weight in the log, is the kind of kit', () {
      NextSets after(
        double kg,
        String? kit, [
        MassUnit unit = MassUnit.kilograms,
      ]) => _next(
        <Session>[
          _did(3, <(double, int)>[(kg, 12), (kg, 12), (kg, 12)]),
        ],
        equipment: kit,
        unit: unit,
      );

      expect(after(9, 'Dumbbell').weight!.kilograms, 10);
      expect(after(60, 'Barbell').weight!.kilograms, 62.5);
      expect(after(40, 'Machine').weight!.kilograms, 45);
      // Typed by hand, so the catalogue has nothing to say.
      expect(after(60, null).weight!.kilograms, 62.5);
      // In pounds the step is one they could load.
      final lb = after(Mass.pounds(135).kilograms, 'Barbell', MassUnit.pounds);
      expect(lb.weight!.label(MassUnit.pounds), '140 lb');
    });
  });

  group('a big jump is earned with reps', () {
    test('ten at 9 kg does not mean ten at 10 kg', () {
      // The next pair up is 11% heavier, which is why a lateral raise sits at
      // one weight for months.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(9, 10), (9, 10), (9, 10)]),
      ]);
      expect(next.call, ProgressionCall.reps);
      expect(next.sets, hasLength(3));
      expect(next.sets.every((s) => s.weightKg == 9 && s.reps == 12), isTrue);
      expect(next.then!.kilograms, 10);
      expect(
        next.reason(MassUnit.kilograms),
        '9 kg again, for 12 this time. 10 kg is a big jump, '
        'so all 3 sets of 12 first.',
      );
    });

    test('part of the way there is still the reps', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(9, 12), (9, 11), (9, 10)]),
        _did(6, <(double, int)>[(9, 10), (9, 10), (9, 10)]),
      ]);
      expect(next.call, ProgressionCall.reps);
      expect(next.sets.first.reps, 12);
    });

    test('two over on every set moves it', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(9, 12), (9, 12), (9, 12)]),
        _did(6, <(double, int)>[(9, 10), (9, 10), (9, 10)]),
      ]);
      expect(next.call, ProgressionCall.up);
      expect(next.weight!.kilograms, 10);
      // Back to the target at the new weight, not the twelve that earned it.
      expect(next.sets.first.reps, 10);
    });

    test(
      'a step inside a tenth of the weight needs no more than the target',
      () {
        final next = _next(<Session>[
          _did(3, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
        ]);
        expect(next.call, ProgressionCall.up);
        expect(next.weight!.kilograms, 32);
      },
    );
  });

  group('the target, when the workout names none', () {
    test('is the reps they usually open with, not last time\'s best', () {
      // Up to 32 last time and it went 7, 6, 5. Seven is not the new target:
      // the weight would climb while the reps fell.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(32, 7), (32, 6), (32, 5)]),
        _did(6, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
        _did(9, <(double, int)>[(30, 10), (30, 10), (30, 8)]),
      ], repTarget: null);
      expect(next.target, 10);
      expect(next.call, ProgressionCall.hold);
      expect(next.sets.every((s) => s.weightKg == 32 && s.reps == 10), isTrue);
    });

    test('a session of extra reps does not become the target', () {
      // Asked for twelve to earn the jump, and got them. The target is still
      // ten, so the weight moves instead of fourteen being asked for.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(9, 12), (9, 12), (9, 12)]),
        _did(6, <(double, int)>[(9, 10), (9, 10), (9, 10)]),
      ], repTarget: null);
      expect(next.target, 10);
      expect(next.call, ProgressionCall.up);
      expect(next.weight!.kilograms, 10);
    });

    test('with one session to go on, is what its first set did', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(30, 10), (30, 8), (30, 6)]),
      ], repTarget: null);
      expect(next.target, 10);
      expect(next.call, ProgressionCall.hold);
    });
  });

  group('when last time is the wrong place to start', () {
    test('the first set well short twice running comes down a step', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[(32, 7), (32, 6), (32, 5)]),
        _did(6, <(double, int)>[(32, 8), (32, 6), (32, 5)]),
        _did(9, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.back);
      expect(next.weight!.kilograms, 30);
      expect(
        next.reason(MassUnit.kilograms),
        'Down to 30 kg. The first set came up short twice at 32 kg.',
      );
    });

    test(
      'once is a bad day, and later sets falling away is not the weight',
      () {
        expect(
          _next(<Session>[
            _did(3, <(double, int)>[(32, 7), (32, 6), (32, 5)]),
            _did(6, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
          ]).call,
          ProgressionCall.hold,
        );
        // First set there both times; it is the third that goes.
        expect(
          _next(<Session>[
            _did(3, <(double, int)>[(30, 10), (30, 10), (30, 4)]),
            _did(6, <(double, int)>[(30, 10), (30, 10), (30, 5)]),
          ]).call,
          ProgressionCall.hold,
        );
      },
    );

    test('four weeks away comes back a step lighter, even off a good day', () {
      final next = _next(<Session>[
        _did(30, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
        _did(40, <(double, int)>[(28, 10), (28, 10), (28, 10)]),
      ]);
      expect(next.call, ProgressionCall.returning);
      expect(next.weight!.kilograms, 28);
      expect(
        next.reason(MassUnit.kilograms),
        '28 kg, a step lighter. 4 weeks since you did this.',
      );
    });

    test('three weeks away is not a break', () {
      final next = _next(<Session>[
        _did(22, <(double, int)>[(30, 10), (30, 10), (30, 10)]),
      ]);
      expect(next.call, ProgressionCall.up);
    });
  });

  group('what is not a set', () {
    test('warm-ups, unticked rows and rows ticked empty', () {
      final on = now.subtract(const Duration(days: 3));
      final next = _next(<Session>[
        Session(
          id: 'a',
          name: 'Push',
          startedAt: on,
          endedAt: on.add(const Duration(hours: 1)),
          exercises: <SessionExercise>[
            SessionExercise(
              id: 'e',
              name: lift,
              orderIndex: 0,
              sets: <SessionSet>[
                _set(60, 10, type: SetType.warmup),
                _set(50, 10, done: false),
                _set(0, 0),
                _set(30, 10),
                _set(30, 10),
                _set(30, 10),
              ],
            ),
          ],
        ),
      ]);
      expect(next.call, ProgressionCall.up);
      expect(next.from!.kilograms, 30);
    });

    test('a session of nothing but empty ticks is not last time', () {
      // Older logs have them, and a saved workout opened blank after one.
      final next = _next(<Session>[
        _did(3, <(double, int)>[(0, 0), (0, 0), (0, 0)]),
        _did(10, <(double, int)>[(30, 10), (30, 10), (30, 8)]),
      ]);
      expect(next.call, ProgressionCall.hold);
      expect(next.weight!.kilograms, 30);
    });

    test('the session in progress, and other movements', () {
      final next = _next(<Session>[
        _did(0, <(double, int)>[
          (40, 10),
          (40, 10),
          (40, 10),
        ], inProgress: true),
        _did(1, <(double, int)>[
          (50, 10),
          (50, 10),
          (50, 10),
        ], name: 'Barbell Row'),
        _did(3, <(double, int)>[(30, 10), (30, 10), (30, 9)]),
      ]);
      expect(next.weight!.kilograms, 30);
    });
  });

  group('nothing to put a number on', () {
    test('never done opens blank, with the advice a coach would give', () {
      final next = _next(<Session>[]);
      expect(next.call, ProgressionCall.first);
      expect(next.weight, isNull);
      expect(next.sets.every((s) => s.weightKg == 0 && s.reps == 10), isTrue);
      expect(
        next.reason(MassUnit.kilograms),
        startsWith('Pick a weight you could do 10 with comfortably'),
      );
    });

    test('bodyweight is asked for its reps, and never for a weight', () {
      // It used to read as never done, every session, and ask for a weight.
      final next = _next(
        <Session>[
          _did(3, <(double, int)>[(0, 8), (0, 7), (0, 6)]),
        ],
        repTarget: null,
        equipment: 'Bodyweight',
      );
      expect(next.call, ProgressionCall.bodyweight);
      expect(next.sets.every((s) => s.weightKg == 0 && s.reps == 8), isTrue);
      // The card's last-time line says what was done; there is no weight to
      // say anything about.
      expect(next.reason(MassUnit.kilograms), isNull);
    });

    test('timed work opens as it was done', () {
      final on = now.subtract(const Duration(days: 3));
      final next = _next(<Session>[
        Session(
          id: 'a',
          name: 'Core',
          startedAt: on,
          endedAt: on.add(const Duration(hours: 1)),
          exercises: <SessionExercise>[
            SessionExercise(
              id: 'e',
              name: lift,
              orderIndex: 0,
              sets: <SessionSet>[_set(0, 0, seconds: 60)],
            ),
          ],
        ),
      ], repTarget: null);
      expect(next.call, ProgressionCall.asBefore);
      expect(next.reason(MassUnit.kilograms), isNull);
    });

    test('the lightest weight there is has no step down', () {
      final next = _next(<Session>[
        _did(40, <(double, int)>[(1, 10), (1, 10), (1, 9)]),
      ]);
      expect(next.call, ProgressionCall.hold);
      expect(next.weight!.kilograms, 1);
    });
  });

  // Decision 0014.
  group('how the session felt', () {
    const got = <(double, int)>[(60, 8), (60, 8), (60, 8)];
    const missed = <(double, int)>[(60, 8), (60, 8), (60, 6)];

    NextSets barbell(List<Session> log, {int? repTarget = 8}) =>
        _next(log, repTarget: repTarget, equipment: 'Barbell');

    test('all out holds a rise that was earned', () {
      final next = barbell(<Session>[
        _did(3, got, feel: SessionFeel.allOut),
        _did(6, missed),
      ]);
      expect(next.call, ProgressionCall.hold);
      expect(next.sets, hasLength(3));
      expect(next.sets.every((s) => s.weightKg == 60 && s.reps == 8), isTrue);
      expect(next.from, isNull);
      expect(
        next.reason(MassUnit.kilograms),
        'Holding 60 kg. You got every set, and said it was all out.',
      );
    });

    test('and only once: the same session again rises as usual', () {
      for (final feel in <SessionFeel?>[null, SessionFeel.fine]) {
        final next = barbell(<Session>[
          _did(3, got, feel: feel),
          _did(6, got, feel: SessionFeel.allOut),
        ]);
        expect(next.call, ProgressionCall.up);
        expect(next.weight!.kilograms, 62.5);
        expect(next.feel, isNull);
        expect(
          next.reason(MassUnit.kilograms),
          'Up to 62.5 kg. You got all 3 sets of 8 at 60 kg.',
        );
      }
    });

    test('a held big jump asks for the reps that earned it', () {
      // 9 to 10 kg is 11%, earned with twelves. Asked for tens again it would
      // have to be earned twice over.
      const twelves = <(double, int)>[(9, 12), (9, 12), (9, 12)];
      final held = _next(<Session>[_did(3, twelves, feel: SessionFeel.allOut)]);
      expect(held.call, ProgressionCall.hold);
      expect(held.sets.every((s) => s.weightKg == 9 && s.reps == 12), isTrue);
      final after = _next(<Session>[
        _did(1, twelves),
        _did(3, twelves, feel: SessionFeel.allOut),
      ]);
      expect(after.call, ProgressionCall.up);
      expect(after.weight!.kilograms, 10);
    });

    test('easy takes two steps', () {
      final next = barbell(<Session>[_did(3, got, feel: SessionFeel.easy)]);
      expect(next.call, ProgressionCall.up);
      expect(next.weight!.kilograms, 65);
      expect(next.from!.kilograms, 60);
      expect(next.sets.every((s) => s.weightKg == 65 && s.reps == 8), isTrue);
      expect(
        next.reason(MassUnit.kilograms),
        'Up two steps to 65 kg. You got all 3 sets of 8 at 60 kg, '
        'and said it was easy.',
      );
    });

    test('easy climbs the weights they have used', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[
          (100, 10),
          (100, 10),
          (100, 10),
        ], feel: SessionFeel.easy),
        _did(6, <(double, int)>[(104, 6), (109, 4), (100, 8)]),
      ], equipment: 'Machine');
      expect(next.weight!.kilograms, 109);
    });

    test('easy is one step where two would be a big jump', () {
      // 40 to 45 is 12.5%.
      final next = barbell(<Session>[
        _did(3, <(double, int)>[
          (40, 8),
          (40, 8),
          (40, 8),
        ], feel: SessionFeel.easy),
      ]);
      expect(next.call, ProgressionCall.up);
      expect(next.weight!.kilograms, 42.5);
      expect(next.feel, isNull);
      expect(
        next.reason(MassUnit.kilograms),
        'Up to 42.5 kg. You got all 3 sets of 8 at 40 kg.',
      );
      // Exactly a tenth is not past it.
      expect(
        barbell(<Session>[
          _did(3, <(double, int)>[
            (50, 8),
            (50, 8),
            (50, 8),
          ], feel: SessionFeel.easy),
        ]).weight!.kilograms,
        55,
      );
    });

    test('easy does not skip the reps a big jump is earned with', () {
      final next = _next(<Session>[
        _did(3, <(double, int)>[
          (9, 10),
          (9, 10),
          (9, 10),
        ], feel: SessionFeel.easy),
      ]);
      expect(next.call, ProgressionCall.reps);
      expect(next.weight!.kilograms, 9);
      expect(next.target, 12);
    });

    test('fine and hard are the rule as it stands', () {
      for (final log in <List<Session> Function(SessionFeel?)>[
        (f) => <Session>[_did(3, got, feel: f)],
        (f) => <Session>[_did(3, missed, feel: f)],
      ]) {
        final plain = barbell(log(null));
        for (final feel in <SessionFeel>[SessionFeel.fine, SessionFeel.hard]) {
          final next = barbell(log(feel));
          expect(next.sets, plain.sets);
          expect(next.call, plain.call);
          expect(next.feel, isNull);
          expect(
            next.reason(MassUnit.kilograms),
            plain.reason(MassUnit.kilograms),
          );
        }
      }
    });

    test('a rise that was not earned is not changed by any answer', () {
      for (final feel in SessionFeel.values) {
        final next = barbell(<Session>[_did(3, missed, feel: feel)]);
        expect(next.call, ProgressionCall.hold);
        expect(next.weight!.kilograms, 60);
        expect(
          next.reason(MassUnit.kilograms),
          '60 kg again. All 3 sets of 8 moves it up.',
        );
      }
    });

    test('nor is a weight coming down', () {
      const short = <(double, int)>[(60, 6), (60, 5), (60, 5)];
      for (final feel in SessionFeel.values) {
        final next = barbell(<Session>[
          _did(3, short, feel: feel),
          _did(6, short, feel: feel),
        ]);
        expect(next.call, ProgressionCall.back);
        expect(next.weight!.kilograms, 57.5);
      }
    });

    test('nor a return after a long gap, even with no step down to take', () {
      for (final feel in SessionFeel.values) {
        final next = barbell(<Session>[_did(29, got, feel: feel)]);
        expect(next.call, ProgressionCall.returning);
        expect(next.weight!.kilograms, 57.5);

        final lightest = barbell(<Session>[
          _did(29, <(double, int)>[(2, 12), (2, 12), (2, 12)], feel: feel),
        ]);
        expect(lightest.call, ProgressionCall.up);
        expect(lightest.weight!.kilograms, 4.5);
      }
    });

    test('is read off the last session the lift was in, not the last one', () {
      final next = barbell(<Session>[
        _did(1, got, name: 'Barbell Back Squat', feel: SessionFeel.allOut),
        _did(3, got, feel: SessionFeel.easy),
      ]);
      expect(next.weight!.kilograms, 65);
    });
  });
}
