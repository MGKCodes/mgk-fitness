import '../../tracking/domain/session.dart';
import '../../tracking/domain/workout_library.dart';
import 'week_of_workouts.dart';

/// The week a lifter already trains, read off their log.
///
/// The first of the options a lifter with a routine is shown when they ask
/// for a plan, and the only one that costs no coaching: it is their own
/// saved workouts, on the days they said they train, in the order they do
/// them. Worked out here and not by a coach because nothing about it is a
/// judgement: it is what the log says.
///
/// Pure.

/// How far back a routine is looked for. Two months: long enough to see a
/// rotation through a holiday, short enough that what somebody did in the
/// spring is not called what they do.
const Duration routineWindow = Duration(days: 56);

/// The fewest sessions from saved workouts that make a routine. Under it
/// there is nothing to keep, and the coach builds from a blank page.
const int routineSessions = 3;

/// The saved workout for each of [weekdays], or null when [log] shows no
/// routine: fewer than [routineSessions] finished sessions started from a
/// workout still in [saved], in the [routineWindow] before [now].
///
/// When they have trained on every one of [weekdays], each day is the workout
/// they most often did on it. When any day is new to them the week is their
/// rotation run through the days in order, starting from a day they do train
/// on so that day keeps its workout: push, pull, legs moved to three new
/// days, or stretched over six, is still push, pull, legs in that order.
/// Mixing the two put the same workout on back-to-back days.
Map<int, DayChoice>? routineWeek({
  required List<Session> log,
  required List<SavedWorkout> saved,
  required List<int> weekdays,
  required DateTime now,
}) {
  final byId = <String, SavedWorkout>{for (final w in saved) w.id: w};
  final since = now.subtract(routineWindow);
  final recent = <Session>[
    for (final s in log)
      if (s.endedAt != null &&
          byId.containsKey(s.templateId) &&
          s.startedAt.isAfter(since))
        s,
  ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  final days = weekdays.toSet().toList()..sort();
  if (recent.length < routineSessions || days.isEmpty) return null;

  // The rotation: each workout once, in the order of the latest round. Read
  // newest first and turned round, so it runs the way they train it.
  final seen = <String>{};
  final rotation = <String>[
    for (final s in recent)
      if (seen.add(s.templateId!)) s.templateId!,
  ].reversed.toList();
  String after(String id) =>
      rotation[(rotation.indexOf(id) + 1) % rotation.length];

  // What each day is, where the log says. `recent` is newest first, so the
  // first to reach a count wins a tie: the more recent habit.
  final known = <int, String>{};
  for (final d in days) {
    final counts = <String, int>{};
    for (final s in recent) {
      if (s.startedAt.weekday != d) continue;
      counts[s.templateId!] = (counts[s.templateId!] ?? 0) + 1;
    }
    String? best;
    for (final e in counts.entries) {
      if (best == null || e.value > counts[best]!) best = e.key;
    }
    if (best != null) known[d] = best;
  }

  final chosen = <int, String>{};
  if (known.length == days.length) {
    chosen.addAll(known);
  } else {
    // The rotation, round the week from a day they do train on. With none,
    // the week opens on whatever follows their last session.
    final start = days.indexWhere(known.containsKey);
    var next = start < 0
        ? after(recent.first.templateId!)
        : known[days[start]]!;
    for (var i = 0; i < days.length; i++) {
      chosen[days[((start < 0 ? 0 : start) + i) % days.length]] = next;
      next = after(next);
    }
  }

  return <int, DayChoice>{
    for (final d in days) d: DayChoice.workout(byId[chosen[d]]!),
  };
}
