import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/planning/domain/routine_week.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

SavedWorkout _workout(String id, String name, List<TemplateMovement> m) =>
    SavedWorkout(id: id, name: name, movements: m, savedAt: DateTime(2026, 11));

final _push = _workout('w-push', 'Push', const <TemplateMovement>[
  TemplateMovement('Bench Press', sets: 4, repTarget: 6),
  TemplateMovement('Dips'),
]);
final _pull = _workout('w-pull', 'Pull', const <TemplateMovement>[
  TemplateMovement('Barbell Row', sets: 3, repTarget: 8),
]);
final _legs = _workout('w-legs', 'Legs', const <TemplateMovement>[
  TemplateMovement('Barbell Back Squat', sets: 3, repTarget: 5),
]);
final _saved = <SavedWorkout>[_push, _pull, _legs];

var _n = 0;
Session _session(String? workout, DateTime at, {bool finished = true}) =>
    Session(
      id: 's-${++_n}',
      name: 'x',
      startedAt: at,
      endedAt: finished ? at.add(const Duration(hours: 1)) : null,
      templateId: workout,
    );

/// Monday 21 December 2026.
final _now = DateTime(2026, 12, 21, 12);

/// Push, pull, legs on Monday, Wednesday and Friday, for [weeks] weeks back.
List<Session> _ppl({int weeks = 3}) => <Session>[
  for (var w = 1; w <= weeks; w++) ...<Session>[
    _session('w-push', DateTime(2026, 12, 21 - 7 * w, 18)),
    _session('w-pull', DateTime(2026, 12, 23 - 7 * w, 18)),
    _session('w-legs', DateTime(2026, 12, 25 - 7 * w, 18)),
  ],
];

List<String?> _names(Map<int, DayChoice>? week) => <String?>[
  for (final d in (week?.keys.toList() ?? <int>[])..sort()) week![d]!.label,
];

void main() {
  group('the routine a log shows', () {
    test('each day is the workout they do on it', () {
      final week = routineWeek(
        log: _ppl(),
        saved: _saved,
        weekdays: const <int>[1, 3, 5],
        now: _now,
      );

      expect(week!.keys, <int>[1, 3, 5]);
      expect(_names(week), <String>['Push', 'Pull', 'Legs']);
      expect(week[1]!.workout, _push);
    });

    test('moved to other days, it keeps its order', () {
      // Tuesday, Thursday, Saturday: none of them a day they have trained.
      final week = routineWeek(
        log: _ppl(),
        saved: _saved,
        weekdays: const <int>[2, 4, 6],
        now: _now,
      );

      // The last session was legs, so the week opens on what follows it.
      expect(_names(week), <String>['Push', 'Pull', 'Legs']);
    });

    test('a day new to them makes the week the rotation, in order', () {
      final week = routineWeek(
        log: _ppl(),
        saved: _saved,
        // Monday is push; Tuesday and Thursday are new.
        weekdays: const <int>[1, 2, 4],
        now: _now,
      );

      expect(_names(week), <String>['Push', 'Pull', 'Legs']);
    });

    test('six days is the rotation twice', () {
      final week = routineWeek(
        log: _ppl(),
        saved: _saved,
        weekdays: const <int>[1, 2, 3, 4, 5, 6],
        now: _now,
      );

      expect(_names(week), <String>[
        'Push',
        'Pull',
        'Legs',
        'Push',
        'Pull',
        'Legs',
      ]);
    });

    test('the workout done most on a day is that day', () {
      final log = <Session>[
        ..._ppl(),
        // Once, a Monday went to legs.
        _session('w-legs', DateTime(2026, 11, 23, 18)),
      ];

      final week = routineWeek(
        log: log,
        saved: _saved,
        weekdays: const <int>[1],
        now: _now,
      );

      expect(_names(week), <String>['Push']);
    });
  });

  group('no routine to keep', () {
    test('fewer than three sessions from saved workouts', () {
      expect(
        routineWeek(
          log: _ppl(weeks: 1).take(2).toList(),
          saved: _saved,
          weekdays: const <int>[1, 3, 5],
          now: _now,
        ),
        isNull,
      );
    });

    test('sessions that were not from a saved workout do not count', () {
      final log = <Session>[
        for (var i = 1; i <= 6; i++) _session(null, DateTime(2026, 12, i, 18)),
      ];
      expect(
        routineWeek(log: log, saved: _saved, weekdays: const [1], now: _now),
        isNull,
      );
    });

    test('nor from a workout since deleted, nor ones still open', () {
      final log = <Session>[
        for (var i = 1; i <= 4; i++)
          _session('w-gone', DateTime(2026, 12, i, 18)),
        for (var i = 5; i <= 8; i++)
          _session('w-push', DateTime(2026, 12, i, 18), finished: false),
      ];
      expect(
        routineWeek(log: log, saved: _saved, weekdays: const [1], now: _now),
        isNull,
      );
    });

    test('what they did in the spring is not what they do', () {
      final log = <Session>[
        for (var i = 1; i <= 9; i++) _session('w-push', DateTime(2026, 4, i)),
      ];
      expect(
        routineWeek(log: log, saved: _saved, weekdays: const [1], now: _now),
        isNull,
      );
    });
  });

  group("a coach's day beside the workout of that name", () {
    MovementSlot slot(String movement, int sets, int reps) => MovementSlot(
      id: movement,
      role: 'r',
      movement: movement,
      isMain: false,
      sets: sets,
      reps: reps,
    );

    test('the same day is no changes', () {
      final changes = changesTo(_push, <MovementSlot>[
        slot('Bench Press', 4, 6),
        // Dips has no rep target. The coach has to write one; that is not a
        // change, and it is not kept.
        slot('dips', 3, 12),
      ]);

      expect(changes.isEmpty, isTrue);
      final after = workoutFromDay(_push, <MovementSlot>[
        slot('Bench Press', 4, 6),
        slot('dips', 3, 12),
      ]);
      expect(after.movements.last.name, 'Dips');
      expect(after.movements.last.repTarget, isNull);
    });

    test('what is added, dropped, renumbered and moved is each named', () {
      final mine = _workout('w', 'Push', const <TemplateMovement>[
        TemplateMovement('Bench Press', sets: 4, repTarget: 6),
        TemplateMovement('Dips'),
        TemplateMovement('Cable Fly', sets: 3, repTarget: 12),
      ]);
      final day = <MovementSlot>[
        slot('Cable Fly', 3, 12),
        slot('Bench Press', 3, 8),
        slot('Overhead Press', 3, 10),
      ];

      final changes = changesTo(mine, day);

      expect(changes.added, <String>['Overhead Press']);
      expect(changes.removed, <String>['Dips']);
      expect(changes.changed.single.name, 'Bench Press');
      expect(changes.changed.single.from, '4 × 6');
      expect(changes.changed.single.to, '3 × 8');
      expect(changes.reordered, isTrue);

      final after = workoutFromDay(mine, day);
      expect(after.id, 'w');
      expect(after.movementNames, <String>[
        'Cable Fly',
        'Bench Press',
        'Overhead Press',
      ]);
      expect(after.movements[1].sets, 3);
      expect(after.movements[1].repTarget, 8);
      expect(after.movements[2].repTarget, 10);
    });

    test('more sets on a movement with no rep target is sets alone', () {
      final changes = changesTo(_push, <MovementSlot>[
        slot('Bench Press', 4, 6),
        slot('Dips', 4, 10),
      ]);

      expect(changes.changed.single.from, '3 sets');
      expect(changes.changed.single.to, '4 sets');
    });
  });

  group("a coach's plan laid over the lifter's workouts", () {
    StandingPlan coachPlan() => const StandingPlan(
      id: 'plan-c',
      name: 'Push / Pull / Arms',
      dayOrder: <String>['push', 'Pull', 'Arms'],
      weekdays: <int>[1, 3, 5],
      rationale: 'Your rows now come first.',
      slots: <String, List<MovementSlot>>{
        'push': <MovementSlot>[
          MovementSlot(
            id: 'a',
            role: 'horizontal press',
            movement: 'Bench Press',
            isMain: true,
            sets: 4,
            reps: 6,
          ),
          MovementSlot(
            id: 'b',
            role: 'dip',
            movement: 'Dips',
            isMain: false,
            sets: 3,
            reps: 10,
          ),
        ],
        'Pull': <MovementSlot>[
          MovementSlot(
            id: 'c',
            role: 'row',
            movement: 'Barbell Row',
            isMain: true,
            sets: 4,
            reps: 8,
          ),
        ],
        'Arms': <MovementSlot>[
          MovementSlot(
            id: 'd',
            role: 'curl',
            movement: 'Dumbbell Bicep Curl',
            isMain: false,
            sets: 3,
            reps: 12,
          ),
        ],
      },
    );

    test('a day named for a workout is that workout, changed', () {
      final laid = coachPlanOverWorkouts(coachPlan(), _saved);

      // Push is unchanged, Pull has a fourth set, Arms is the coach's own.
      expect(laid.plan.workoutIds, <String?>['w-push', 'w-pull', null]);
      expect(laid.changed.map((w) => w.id), <String>['w-pull']);
      expect(laid.changed.single.movements.single.sets, 4);

      // The day takes the workout's name and reads from it.
      expect(laid.plan.dayOrder, <String>['Push', 'Pull', 'Arms']);
      expect(laid.plan.slots['Pull']!.single.sets, 4);
      // What the coach said the movement is for comes with it.
      expect(laid.plan.slots['Push']!.first.role, 'horizontal press');
      expect(laid.plan.slots['Push']!.first.isMain, isTrue);
      expect(laid.plan.slots['Arms']!.single.movement, 'Dumbbell Bicep Curl');
      expect(laid.plan.rationale, 'Your rows now come first.');
    });
  });
}
