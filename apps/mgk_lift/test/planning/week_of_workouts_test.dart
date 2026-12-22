import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/planning/data/cached_standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';

SavedWorkout _workout(
  String id,
  String name,
  List<TemplateMovement> movements,
) => SavedWorkout(
  id: id,
  name: name,
  movements: movements,
  savedAt: DateTime(2026, 12, 1),
);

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

/// A plan a coach built, before a day could be a saved workout.
const _coachPlan = StandingPlan(
  id: 'plan-1',
  name: 'Upper / Lower',
  dayOrder: <String>['Upper', 'Lower'],
  weekdays: <int>[DateTime.monday, DateTime.thursday],
  rationale: 'Two days, everything twice.',
  slots: <String, List<MovementSlot>>{
    'Upper': <MovementSlot>[
      MovementSlot(
        id: 'plan-1-0',
        role: 'horizontal push',
        movement: 'Bench Press',
        isMain: true,
        sets: 4,
        reps: 6,
      ),
    ],
    'Lower': <MovementSlot>[
      MovementSlot(
        id: 'plan-1-1',
        role: 'squat',
        movement: 'Barbell Back Squat',
        isMain: true,
        sets: 4,
        reps: 6,
      ),
    ],
  },
);

void main() {
  group('a week made of saved workouts', () {
    test('each training day is its workout, in weekday order', () {
      final plan = weekOfWorkouts(
        id: 'plan-2',
        byWeekday: <int, SavedWorkout>{
          DateTime.friday: _legs,
          DateTime.monday: _push,
          DateTime.wednesday: _pull,
        },
      );

      expect(plan.weekdays, <int>[1, 3, 5]);
      expect(plan.dayOrder, <String>['Push', 'Pull', 'Legs']);
      expect(plan.workoutIds, <String?>['w-push', 'w-pull', 'w-legs']);
      expect(plan.name, 'Push / Pull / Legs');
      expect(plan.dayFor(DateTime(2026, 12, 23)), 'Pull'); // a Wednesday
      expect(plan.workoutFor('Legs'), 'w-legs');
    });

    test("a day's slots are the workout's movements, sets and reps", () {
      final plan = weekOfWorkouts(
        id: 'plan-2',
        byWeekday: <int, SavedWorkout>{DateTime.monday: _push},
      );

      final slots = plan.slots['Push']!;
      expect(slots.map((s) => s.movement), <String>['Bench Press', 'Dips']);
      expect(slots.first.sets, 4);
      expect(slots.first.reps, 6);
      // No rep target on the workout is none on the plan, not an invented 10.
      expect(slots.last.reps, 0);
      expect(slots.map((s) => s.id).toSet(), hasLength(2));
    });

    test('a workout done twice is one day name, written once', () {
      final plan = weekOfWorkouts(
        id: 'plan-2',
        byWeekday: <int, SavedWorkout>{
          DateTime.monday: _push,
          DateTime.wednesday: _legs,
          DateTime.friday: _push,
        },
      );

      expect(plan.dayOrder, <String>['Push', 'Legs', 'Push']);
      expect(plan.slots.keys, <String>['Push', 'Legs']);
      expect(plan.name, 'Push / Legs');
    });

    test('two workouts of one name are told apart', () {
      final other = _workout('w-push-b', 'Push', const <TemplateMovement>[
        TemplateMovement('Overhead Press'),
      ]);
      final plan = weekOfWorkouts(
        id: 'plan-2',
        byWeekday: <int, SavedWorkout>{
          DateTime.monday: _push,
          DateTime.thursday: other,
        },
      );

      expect(plan.dayOrder, <String>['Push', 'Push (2)']);
      expect(plan.slots['Push (2)']!.single.movement, 'Overhead Press');
    });

    test('a movement the last plan held keeps the role a coach gave it', () {
      final plan = weekOfWorkouts(
        id: 'plan-2',
        byWeekday: <int, SavedWorkout>{DateTime.monday: _push},
        previous: _coachPlan,
        roleOf: (name) => name == 'Dips' ? 'Chest' : null,
      );

      final bench = plan.slots['Push']!.first;
      expect(bench.role, 'horizontal push');
      expect(bench.isMain, isTrue);
      // One it did not hold is what the catalogue says, and never a main lift
      // on the app's own say-so.
      final dips = plan.slots['Push']!.last;
      expect(dips.role, 'chest');
      expect(dips.isMain, isFalse);
    });

    test('a long week is called "Your week"', () {
      expect(planNameFor(<String>['A', 'B', 'C', 'D', 'E']), 'Your week');
      expect(
        planNameFor(<String>['Chest and shoulders', 'Back and biceps', 'X']),
        'Your week',
      );
      expect(planNameFor(<String>[]), 'Your week');
    });
  });

  group('a week changed from the one before', () {
    test('moving its days keeps the plan, its name and its reason', () {
      final moved = weekOf(
        id: 'plan-2',
        byWeekday: <int, DayChoice>{
          DateTime.tuesday: DayChoice.kept('Upper', _coachPlan.slots['Upper']!),
          DateTime.friday: DayChoice.kept('Lower', _coachPlan.slots['Lower']!),
        },
        previous: _coachPlan,
      );

      expect(moved.weekdays, <int>[DateTime.tuesday, DateTime.friday]);
      expect(moved.name, 'Upper / Lower');
      expect(moved.rationale, 'Two days, everything twice.');
      expect(moved.workoutIds, <String?>[null, null]);
      final bench = moved.slots['Upper']!.single;
      expect(bench.id, 'plan-2-0-0');
      expect(bench.isMain, isTrue);
      expect(bench.reps, 6);
    });

    test('so does making one of its days a saved workout', () {
      final upper = _workout('w-upper', 'Upper', const <TemplateMovement>[
        TemplateMovement('Bench Press', sets: 4, repTarget: 6),
      ]);
      final choices = choicesOf(_coachPlan, const <SavedWorkout>[])
        ..[DateTime.monday] = DayChoice.workout(upper);

      final plan = weekOf(
        id: 'plan-2',
        byWeekday: choices,
        previous: _coachPlan,
      );

      expect(plan.dayOrder, <String>['Upper', 'Lower']);
      expect(plan.workoutIds, <String?>['w-upper', null]);
      expect(plan.rationale, 'Two days, everything twice.');
    });

    test('a week of other days is a new plan, with no reason borrowed', () {
      final plan = weekOf(
        id: 'plan-2',
        byWeekday: <int, DayChoice>{
          DateTime.monday: DayChoice.workout(_push),
          DateTime.thursday: DayChoice.kept(
            'Lower',
            _coachPlan.slots['Lower']!,
          ),
        },
        previous: _coachPlan,
      );

      expect(plan.name, 'Push / Lower');
      expect(plan.rationale, isNull);
    });

    test('a plan\'s days as choices: its workouts, and its own days', () {
      final mixed = _coachPlan.copyWith(workoutIds: <String?>['w-push', null]);

      final choices = choicesOf(mixed, <SavedWorkout>[_push]);

      expect(choices.keys, <int>[DateTime.monday, DateTime.thursday]);
      expect(choices[DateTime.monday]!.workout, _push);
      expect(choices[DateTime.thursday]!.label, 'Lower');
      expect(choices[DateTime.thursday]!.movementCount, 1);
    });
  });

  group('a plan read against its workouts', () {
    final plan = weekOfWorkouts(
      id: 'plan-2',
      byWeekday: <int, SavedWorkout>{
        DateTime.monday: _push,
        DateTime.wednesday: _pull,
      },
    );

    test('editing a workout edits the day, with nothing written', () {
      final edited = _workout('w-push', 'Push', const <TemplateMovement>[
        TemplateMovement('Incline Dumbbell Press', sets: 3, repTarget: 10),
      ]);

      final read = planWithWorkouts(plan, <SavedWorkout>[edited, _pull]);

      expect(read.slots['Push']!.single.movement, 'Incline Dumbbell Press');
      expect(read.slots['Pull']!.single.movement, 'Barbell Row');
    });

    test('renaming a workout renames the day', () {
      final renamed = _workout('w-push', 'Chest day', _push.movements);

      final read = planWithWorkouts(plan, <SavedWorkout>[renamed, _pull]);

      expect(read.dayOrder, <String>['Chest day', 'Pull']);
      expect(read.dayFor(DateTime(2026, 12, 21)), 'Chest day'); // a Monday
      expect(read.workoutFor('Chest day'), 'w-push');
      expect(read.slots.keys, <String>['Chest day', 'Pull']);
    });

    test('a day whose workout is gone keeps what the plan was saved with', () {
      final read = planWithWorkouts(plan, <SavedWorkout>[_pull]);

      expect(read.dayOrder, <String>['Push', 'Pull']);
      expect(read.slots['Push']!.map((s) => s.movement), <String>[
        'Bench Press',
        'Dips',
      ]);
    });

    test('a plan with no workouts behind it comes back as it was', () {
      expect(
        identical(
          planWithWorkouts(_coachPlan, <SavedWorkout>[_push]),
          _coachPlan,
        ),
        isTrue,
      );
    });

    test('one day a workout, one day the coach\'s own', () {
      final mixed = _coachPlan.copyWith(workoutIds: <String?>['w-push', null]);

      final read = planWithWorkouts(mixed, <SavedWorkout>[_push]);

      expect(read.dayOrder, <String>['Push', 'Lower']);
      expect(read.slots['Push']!.first.isMain, isTrue);
      expect(read.slots['Lower']!.single.movement, 'Barbell Back Squat');
      expect(read.rationale, 'Two days, everything twice.');
    });
  });

  group('a day as a workout to save', () {
    test('sets and reps come across; no reps stays none', () {
      final movements = movementsOfDay(const <MovementSlot>[
        MovementSlot(
          id: 'a',
          role: 'squat',
          movement: 'Barbell Back Squat',
          isMain: true,
          sets: 4,
          reps: 6,
        ),
        MovementSlot(
          id: 'b',
          role: 'core',
          movement: 'Plank',
          isMain: false,
          sets: 3,
          reps: 0,
        ),
      ]);

      expect(movements.first.name, 'Barbell Back Squat');
      expect(movements.first.sets, 4);
      expect(movements.first.repTarget, 6);
      expect(movements.last.repTarget, isNull);
    });
  });

  group('the copy on the phone', () {
    test('keeps the workout behind each day', () {
      final plan = _coachPlan.copyWith(workoutIds: <String?>['w-push', null]);

      expect(planFromJson(planToJson(plan)).workoutIds, <String?>[
        'w-push',
        null,
      ]);
    });

    test('a copy saved before a day could be a workout reads as none', () {
      final json = planToJson(_coachPlan)..remove('workoutIds');

      final back = planFromJson(json);

      expect(back.workoutIds, isEmpty);
      expect(back.hasWorkouts, isFalse);
      expect(back.workoutFor('Upper'), isNull);
    });
  });
}
