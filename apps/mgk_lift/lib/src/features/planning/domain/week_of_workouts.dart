import '../../tracking/domain/workout_library.dart';
import 'standing_plan.dart';

/// A week made of saved workouts, and a plan read against the workouts it is
/// made of.
///
/// A plan's day points at a saved workout (`StandingPlan.workoutIds`). These
/// are the two directions of that: [weekOfWorkouts] makes a plan from the
/// workouts a lifter put on days, and [planWithWorkouts] fills a plan's slots
/// from the workouts as they stand now, so an edit to a workout is an edit to
/// the plan without anything being written.
///
/// Pure, like `planWithHistory`, which is run on the result.

/// What a movement is for, when a plan needs to say: its muscle group from
/// the catalogue, in the shell. Null is a movement somebody typed themselves.
typedef RoleOf = String? Function(String movement);

/// The role a slot is given when nothing knows better.
const String unknownRole = 'movement';

/// A plan whose training days are [byWeekday]'s workouts, Monday first.
///
/// [previous] is the plan being changed, if there is one: a movement it
/// already held keeps the role and the main-lift mark a coach gave it.
StandingPlan weekOfWorkouts({
  required String id,
  required Map<int, SavedWorkout> byWeekday,
  StandingPlan? previous,
  RoleOf? roleOf,
  DateTime? startedAt,
}) {
  final weekdays = byWeekday.keys.toList()..sort();
  final days = <SavedWorkout>[for (final d in weekdays) byWeekday[d]!];
  final names = _dayNames(days);
  final known = _knownSlots(previous);
  return StandingPlan(
    id: id,
    name: planNameFor(names),
    dayOrder: names,
    weekdays: weekdays,
    workoutIds: <String?>[for (final w in days) w.id],
    startedAt: startedAt,
    slots: <String, List<MovementSlot>>{
      for (final (i, w) in days.indexed)
        names[i]: slotsOf(w, planId: id, day: i, known: known, roleOf: roleOf),
    },
  );
}

/// [plan] with every day that has a saved workout behind it read from
/// [saved]: its name, and its slots.
///
/// A day whose workout is not in [saved] (deleted, or not restored to this
/// phone yet) keeps the name and slots the plan was saved with, so it still
/// shows and still starts. A plan with no workouts behind it comes back
/// untouched, the same object.
StandingPlan planWithWorkouts(
  StandingPlan plan,
  List<SavedWorkout> saved, {
  RoleOf? roleOf,
}) {
  if (plan.workoutIds.every((id) => id == null)) return plan;
  final byId = <String, SavedWorkout>{for (final w in saved) w.id: w};
  final known = _knownSlots(plan);

  // Each day as what it now is: a workout, or what the plan held.
  final days = <SavedWorkout?>[
    for (var i = 0; i < plan.dayOrder.length; i++) byId[plan.workoutAt(i)],
  ];
  final taken = <String>{
    for (final (i, w) in days.indexed)
      if (w == null) plan.dayOrder[i],
  };
  final names = <String>[];
  final nameOf = <String, String>{};
  for (final (i, w) in days.indexed) {
    if (w == null) {
      names.add(plan.dayOrder[i]);
      continue;
    }
    names.add(
      nameOf.putIfAbsent(w.id, () {
        final name = uniqueWorkoutName(w.name, taken);
        taken.add(name);
        return name;
      }),
    );
  }

  return plan.copyWith(
    dayOrder: names,
    slots: <String, List<MovementSlot>>{
      for (final (i, w) in days.indexed)
        names[i]: w == null
            ? plan.slots[plan.dayOrder[i]] ?? const <MovementSlot>[]
            : slotsOf(w, planId: plan.id, day: i, known: known, roleOf: roleOf),
    },
  );
}

/// A saved workout's movements as a plan day's slots.
///
/// [known] is what the plan already said about a movement, by its name in
/// lower case. A rep target the workout does not name is zero, which the
/// plan screen shows as sets alone.
List<MovementSlot> slotsOf(
  SavedWorkout workout, {
  required String planId,
  required int day,
  Map<String, MovementSlot> known = const <String, MovementSlot>{},
  RoleOf? roleOf,
}) => <MovementSlot>[
  for (final (i, m) in workout.movements.indexed)
    MovementSlot(
      id: '$planId-$day-$i',
      role:
          known[m.name.trim().toLowerCase()]?.role ??
          roleOf?.call(m.name)?.toLowerCase() ??
          unknownRole,
      movement: m.name,
      isMain: known[m.name.trim().toLowerCase()]?.isMain ?? false,
      sets: m.sets,
      reps: m.repTarget ?? 0,
    ),
];

/// A day of a plan as a workout to save: what turns a day a coach built into
/// one the lifter can edit.
List<TemplateMovement> movementsOfDay(List<MovementSlot> slots) =>
    <TemplateMovement>[
      for (final s in slots)
        TemplateMovement(
          s.movement,
          sets: s.sets,
          repTarget: s.reps > 0 ? s.reps : null,
        ),
    ];

/// What a week of [days] is called: "Push / Pull / Legs", each name once, or
/// "Your week" when that would not fit a heading.
String planNameFor(List<String> days) {
  final distinct = <String>[];
  for (final d in days) {
    if (!distinct.contains(d)) distinct.add(d);
  }
  final joined = distinct.join(' / ');
  return distinct.isEmpty || distinct.length > 4 || joined.length > 36
      ? 'Your week'
      : joined;
}

/// One name per day. A workout on two days is one name; two workouts of one
/// name are told apart, because the plan's slots are kept by day name.
List<String> _dayNames(List<SavedWorkout> days) {
  final nameOf = <String, String>{};
  final taken = <String>{};
  return <String>[
    for (final w in days)
      nameOf.putIfAbsent(w.id, () {
        final name = uniqueWorkoutName(w.name, taken);
        taken.add(name);
        return name;
      }),
  ];
}

Map<String, MovementSlot> _knownSlots(StandingPlan? plan) =>
    <String, MovementSlot>{
      if (plan != null)
        for (final s in plan.slots.values.expand((d) => d))
          s.movement.trim().toLowerCase(): s,
    };
