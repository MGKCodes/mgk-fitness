import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/planning/domain/planned_movement.dart';
import 'package:mgk_lift/src/features/planning/domain/session_prescription.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_units/mgk_units.dart';

const bench = 'Barbell Bench Press';
final DateTime now = DateTime(2026, 12, 21, 18);

MovementSlot slot({
  String movement = bench,
  bool main = false,
  int sets = 3,
  int reps = 10,
}) => MovementSlot(
  id: 's',
  role: 'r',
  movement: movement,
  isMain: main,
  sets: sets,
  reps: reps,
);

/// A session [daysAgo] days before [now], as `kg x reps` pairs.
Session did(int daysAgo, List<(double, int)> sets, {String movement = bench}) {
  final on = now.subtract(Duration(days: daysAgo));
  return Session(
    id: 'd$daysAgo-$movement',
    name: 'Upper',
    startedAt: on,
    endedAt: on.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e',
        name: movement,
        orderIndex: 0,
        sets: <SessionSet>[
          for (final (kg, reps) in sets)
            SessionSet(
              id: 's',
              setNumber: 1,
              reps: reps,
              weightKg: kg,
              isCompleted: true,
            ),
        ],
      ),
    ],
  );
}

String? equipment(String movement) =>
    movement.startsWith('Dumbbell') ? 'Dumbbell' : 'Barbell';

void main() {
  List<PlannedMovement> day(List<MovementSlot> slots, List<Session> log) =>
      SessionPrescription.forDay(
        slots,
        log: log,
        now: now,
        equipmentOf: equipment,
      );

  group('what this prescribes, and what it does not', () {
    test('sets and reps come from the slot, untouched', () {
      // They are a coaching judgement per movement, not a lookup on the goal.
      final planned = SessionPrescription.forDay(
        <MovementSlot>[
          slot(main: true, sets: 5, reps: 3),
          slot(movement: 'Dumbbell Lateral Raise', sets: 2, reps: 20),
        ],
        log: const <Session>[],
        now: now,
      );
      expect(planned[0].sets, 5);
      expect(planned[0].reps, 3);
      expect(planned[1].sets, 2);
      expect(planned[1].reps, 20);
    });

    test('the weight is the one thing it decides, and it is the log\'s', () {
      final planned = day(
        <MovementSlot>[slot(main: true, reps: 6)],
        <Session>[
          did(3, <(double, int)>[(85, 6), (85, 6), (85, 6)]),
        ],
      );
      expect(planned[0].target!.kilograms, 87.5);
    });
  });

  group('progression is the rule a saved workout uses', () {
    test('every set at the reps the slot asks for moves the weight', () {
      final planned = day(
        <MovementSlot>[slot(reps: 6)],
        <Session>[
          did(3, <(double, int)>[(85, 6), (85, 6), (85, 6)]),
        ],
      );
      expect(planned[0].target!.kilograms, 87.5);
      expect(
        planned[0].note,
        'Up to 87.5 kg. You got all 3 sets of 6 at 85 kg.',
      );
    });

    test('a set short of them holds it', () {
      final planned = day(
        <MovementSlot>[slot(reps: 6)],
        <Session>[
          did(3, <(double, int)>[(85, 6), (85, 6), (85, 4)]),
        ],
      );
      expect(planned[0].target!.kilograms, 85);
      expect(planned[0].note, '85 kg again. All 3 sets of 6 moves it up.');
    });

    test('heavier for fewer reps is not a reason to go heavier still', () {
      // The rule this replaced compared top sets, and 100 for three "beat" 95
      // for ten, so a three-by-ten opened at 102.5.
      final planned = day(
        <MovementSlot>[slot()],
        <Session>[
          did(3, <(double, int)>[(100, 3), (100, 3), (100, 2)]),
          did(10, <(double, int)>[(95, 10), (95, 10), (95, 10)]),
        ],
      );
      expect(planned[0].target!.kilograms, 100);
      expect(planned[0].note, contains('again'));
    });

    test('a big jump asks for two more reps before the weight', () {
      final planned = day(
        <MovementSlot>[slot(movement: 'Dumbbell Lateral Raise', reps: 12)],
        <Session>[
          did(3, <(double, int)>[
            (9, 12),
            (9, 12),
            (9, 12),
          ], movement: 'Dumbbell Lateral Raise'),
        ],
      );
      expect(planned[0].target!.kilograms, 9);
      // The session opens asking for them, not for the slot's twelve.
      expect(planned[0].reps, 14);
      expect(planned[0].render(MassUnit.kilograms), '3 × 14 @ 9 kg');
    });
  });

  group('when there is no history', () {
    test('there is no number, and an instruction instead', () {
      // A blank field is honest about what the app knows and useless to
      // somebody standing in front of a rack.
      final planned = day(<MovementSlot>[slot(reps: 20)], const <Session>[]);
      expect(planned[0].target, isNull);
      expect(planned[0].note, contains('20'));
      expect(planned[0].note, contains('comfortably'));
    });
  });

  test('the goal no longer picks a scheme', () {
    // It is context for the planner now: per c6, strength is where the rep
    // range narrows and size is available across a wide one.
    expect(TrainingGoal.fromAnswer('Get stronger'), TrainingGoal.strength);
    expect(TrainingGoal.fromAnswer('Build muscle'), TrainingGoal.muscle);
    expect(
      TrainingGoal.fromAnswer('Lose fat, keep muscle'),
      TrainingGoal.muscle,
    );
  });
}
