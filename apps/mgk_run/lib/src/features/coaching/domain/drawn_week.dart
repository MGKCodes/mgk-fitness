import 'package:mgk_units/mgk_units.dart';

import 'plan_builder.dart';
import 'plan_shape.dart';
import 'prescribed_distance.dart';
import 'race_day.dart';
import 'stored_plan.dart';
import 'training_plan.dart';

/// The sessions of [slot]'s week as every screen draws them: [stored] when the
/// week has been written, and the plan's own fill of it until then.
TrainingWeek drawnWeek(
  StoredPlan plan,
  SkeletonWeek slot, {
  TrainingWeek? stored,
}) => stored ?? draftWeekFor(plan, slot);

/// [slot] with its figures read off the sessions drawn for it.
///
/// **A week's distance is the sum of its days.** The slot keeps the exact
/// volume the arc was worked out from. The days are whole kilometres, or whole
/// miles, and a stored week may have been changed since, so the slot's own
/// figure over those days was a kilometre out in an ordinary week and ten in
/// some rhythms. What a week is *built* from is still the slot; what it is
/// *said* to be is this.
///
/// In race week that is the running before the race, with no long run: the race
/// is in its place.
SkeletonWeek weekAsDrawn(
  StoredPlan plan,
  SkeletonWeek slot, {
  TrainingWeek? stored,
  UnitSystem unit = UnitSystem.metric,
}) {
  final week = drawnWeek(plan, slot, stored: stored);
  double shown(PlannedSession s) => prescribedMeters(s.distanceMeters, unit);
  final long = week.runs.where((s) => s.kind == SessionKind.long).firstOrNull;
  return SkeletonWeek(
    index: slot.index,
    phase: slot.phase,
    volumeMeters: week.runs.fold<double>(0, (sum, s) => sum + shown(s)),
    longRunMeters: long != null
        ? shown(long)
        // A rhythm has no session called the long run, only a longest one.
        : shapeOf(plan.profile).progresses || raceWeekdayIn(plan, slot) != null
        ? 0
        : prescribedMeters(week.longRunMeters, unit),
    isDeload: slot.isDeload,
    easyOnly: slot.easyOnly,
  );
}

/// Every week of [plan] as [weekAsDrawn], from the [stored] weeks by number.
List<SkeletonWeek> weeksAsDrawn(
  StoredPlan plan, {
  Map<int, TrainingWeek> stored = const <int, TrainingWeek>{},
  UnitSystem unit = UnitSystem.metric,
}) => <SkeletonWeek>[
  for (final slot in plan.skeleton.weeks)
    weekAsDrawn(plan, slot, stored: stored[slot.index], unit: unit),
];
