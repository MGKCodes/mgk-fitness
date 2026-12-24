import 'package:mgk_units/mgk_units.dart';

import '../../tracking/domain/progression.dart';
import '../../tracking/domain/session.dart';
import '../../tracking/domain/template_movement.dart';
import 'planned_movement.dart';
import 'standing_plan.dart';

/// Turns today's slots into today's session.
///
/// ## What this does and does not decide
///
/// **Sets and reps come from the slot.** They are a coaching judgement per
/// movement, made when the plan was built (c6-rep-ranges), and this carries
/// them through.
///
/// **The weight comes from the log, and only from the log.** It is the one
/// thing a coach with all the programming knowledge in the world cannot know
/// about this lifter. That is the same line `SwapValidator` draws: *"the coach
/// prescribes an intensity; the kilograms come from this lifter's own logged
/// sets, or they do not come at all"*.
///
/// ## One rule, shared with saved workouts
///
/// The weight is [Progression.next]'s: up a step when every set reached the
/// slot's reps, held until then. It replaced a rule of this file's own, which
/// added an increment whenever the heaviest set beat the heaviest set before
/// it. A heavier set for fewer reps beats a lighter one for more, so missing
/// the reps at a new weight earned another increase, and a last top set of
/// 100 kg for three opened a three-by-ten at 102.5.
abstract final class SessionPrescription {
  /// The whole session, in the order the slots are trained.
  ///
  /// [log] is every session there is, [now] when the session is opening. Each
  /// movement carries the line that says why its weight is what it is, which
  /// the session shows under its name.
  static List<PlannedMovement> forDay(
    List<MovementSlot> slots, {
    required List<Session> log,
    required DateTime now,
    MassUnit unit = MassUnit.kilograms,
    String? Function(String movement)? equipmentOf,
  }) {
    final opening = openings(
      slots,
      log: log,
      now: now,
      unit: unit,
      equipmentOf: equipmentOf,
    );
    return <PlannedMovement>[
      for (final (i, slot) in slots.indexed)
        _planned(slot, opening[i].next, unit),
    ];
  }

  /// What each slot opens with, in order: the sums [forDay] prescribes from,
  /// for Today to show before the session is started.
  static List<OpeningLift> openings(
    List<MovementSlot> slots, {
    required List<Session> log,
    required DateTime now,
    MassUnit unit = MassUnit.kilograms,
    String? Function(String movement)? equipmentOf,
  }) => <OpeningLift>[
    for (final slot in slots)
      (
        movement: slot.movement,
        next: Progression.next(
          movement: slot.movement,
          sets: slot.sets,
          repTarget: slot.reps,
          log: log,
          now: now,
          equipment: equipmentOf?.call(slot.movement),
          unit: unit,
        ),
      ),
  ];

  static PlannedMovement _planned(
    MovementSlot slot,
    NextSets next,
    MassUnit unit,
  ) {
    return PlannedMovement(
      name: slot.movement,
      sets: slot.sets,
      // The slot's reps, or two more when a big jump is being earned.
      reps: next.target ?? slot.reps,
      target: next.weight,
      note: next.reason(unit),
    );
  }
}

/// What somebody is training for, once it has been reduced to what it changes.
///
/// **Three answers, two schemes.** The intake offers "get stronger", "build
/// muscle" and "lose fat, keep muscle" because those are the three people
/// recognise themselves in. The last two are the same training question — hold
/// the stimulus, keep the volume — and differ in what somebody eats, which is
/// not something this app has any business prescribing.
///
/// It no longer selects a rep scheme. It is passed to the planner as context,
/// where it biases the prescription rather than determining it: per
/// c6-rep-ranges, strength is where the rep range genuinely narrows, and size
/// is available across a wide one.
enum TrainingGoal {
  strength,
  muscle;

  static TrainingGoal fromAnswer(String answer) =>
      answer.toLowerCase().contains('stronger')
      ? TrainingGoal.strength
      : TrainingGoal.muscle;
}
