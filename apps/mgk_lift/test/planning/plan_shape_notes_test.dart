import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_shape.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';

/// A muscle trained once a week used to refuse the plan. It is a note now:
/// the lifter is told, with the reason, and the week is theirs.

MovementSlot _slot(String movement, {int sets = 3, bool isMain = false}) =>
    MovementSlot(
      id: movement,
      role: 'r',
      movement: movement,
      isMain: isMain,
      sets: sets,
      reps: 10,
    );

/// Push, pull and legs on three days, with [chestSets] of direct chest work
/// on the one push day.
StandingPlan _ppl({required int chestSets}) => StandingPlan(
  id: 'p',
  name: 'Push / Pull / Legs',
  dayOrder: const <String>['Push', 'Pull', 'Legs'],
  weekdays: const <int>[DateTime.monday, DateTime.wednesday, DateTime.friday],
  slots: <String, List<MovementSlot>>{
    'Push': <MovementSlot>[
      _slot('Barbell Bench Press', sets: chestSets ~/ 3, isMain: true),
      _slot('Dumbbell Bench Press', sets: chestSets ~/ 3),
      _slot('Incline Dumbbell Press', sets: chestSets - 2 * (chestSets ~/ 3)),
    ],
    'Pull': <MovementSlot>[_slot('Barbell Row')],
    'Legs': <MovementSlot>[_slot('Barbell Back Squat')],
  },
);

void main() {
  test('push, pull and legs on three days is a plan, not a mistake', () {
    // Every muscle once a week, chest at volume: what the two-exposure rule
    // refused, and with it the split most people who lift three days train.
    expect(PlanShape.violations(_ppl(chestSets: 12)), isEmpty);
    expect(PlanShape.isUsable(_ppl(chestSets: 12)), isTrue);
  });

  test('a lot of sets on one day is said, with the reason', () {
    final notes = PlanShape.notes(_ppl(chestSets: 12));

    expect(notes, hasLength(1));
    expect(
      notes.single,
      startsWith('Chest gets about 12 sets, all on one day.'),
    );
    expect(notes.single, contains('two days'));
  });

  test('a short day once a week is not worth a word', () {
    expect(PlanShape.notes(_ppl(chestSets: 9)), isEmpty);
  });

  test('the same sets over two days say nothing', () {
    final twice = StandingPlan(
      id: 'p',
      name: 'Upper / Lower',
      dayOrder: const <String>['Upper', 'Lower', 'Upper', 'Lower'],
      weekdays: const <int>[1, 2, 4, 5],
      slots: <String, List<MovementSlot>>{
        'Upper': <MovementSlot>[
          _slot('Barbell Bench Press', sets: 6, isMain: true),
          _slot('Barbell Row', sets: 6),
        ],
        'Lower': <MovementSlot>[_slot('Barbell Back Squat', sets: 6)],
      },
    );

    expect(PlanShape.notes(twice), isEmpty);
  });

  test('legs are four muscles under one name, so the line is twice as far', () {
    StandingPlan legs(int sets) => StandingPlan(
      id: 'p',
      name: 'Legs',
      dayOrder: const <String>['Legs'],
      weekdays: const <int>[DateTime.monday],
      slots: <String, List<MovementSlot>>{
        'Legs': <MovementSlot>[
          _slot('Barbell Back Squat', sets: sets, isMain: true),
        ],
      },
    );

    expect(PlanShape.notes(legs(10)), isEmpty);
    // Ten sets is the most one movement may carry, so it takes three.
    final heavy = StandingPlan(
      id: 'p',
      name: 'Legs',
      dayOrder: const <String>['Legs'],
      weekdays: const <int>[DateTime.monday],
      slots: <String, List<MovementSlot>>{
        'Legs': <MovementSlot>[
          for (var i = 0; i < 3; i++) _slot('Barbell Back Squat', sets: 8),
        ],
      },
    );
    expect(
      PlanShape.notes(heavy).single,
      startsWith('Legs gets about 24 sets'),
    );
  });
}
