import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/previous_performance.dart';
import '../domain/session.dart';
import 'today_lines.dart';

/// The session being done, in the words and rows its screen shows. Nothing
/// here draws or keeps anything.

/// A place in a session: a lift and one of its sets, or a lift with none yet.
typedef SetSpot = ({SessionExercise lift, SessionSet? set});

/// Whether every set of [session] is an ordinary one, so the third square of
/// every lift is its third set and the columns can be numbered.
bool allNumbered(Session session) => session.exercises.every(
  (e) => e.sets.every((s) => s.setType == SetType.working),
);

/// [session] as rows of the sheet, with [spot] in hand.
List<SheetLine> sessionLines(
  Session session,
  MassUnit unit, {
  required SetSpot? spot,
  required PreviousPerformance? Function(String lift) previous,
}) => <SheetLine>[
  for (final lift in session.exercises)
    _line(
      lift,
      unit,
      inHand: spot?.lift.id == lift.id ? spot?.set?.id : null,
      strong: spot?.lift.id == lift.id,
      previous: previous(lift.name),
    ),
];

SheetLine _line(
  SessionExercise lift,
  MassUnit unit, {
  required String? inHand,
  required bool strong,
  required PreviousPerformance? previous,
}) {
  final weight = weightShown(workingWeight(lift), unit);
  final done = lift.sets.where((s) => s.isCompleted).length;
  return SheetLine(
    id: lift.id,
    name: lift.name,
    strong: strong,
    end: weight,
    squares: <SheetSquare>[
      for (final set in lift.sets)
        setSquare(
          lift,
          set,
          unit,
          inHand: set.id == inHand,
          previous: previous,
        ),
    ],
    semanticsLabel: <String>[
      lift.name,
      lift.sets.isEmpty
          ? 'no sets yet'
          : '$done of ${lift.sets.length} sets logged',
      if (weight.isNotEmpty) '$weight ${unit.suffix}',
    ].join(', '),
  );
}

/// One set as its square: solid white when it was more than the same set last
/// time, for the session as it is done and for the page it ends on.
SheetSquare setSquare(
  SessionExercise lift,
  SessionSet set,
  MassUnit unit, {
  required bool inHand,
  required PreviousPerformance? previous,
}) {
  final beat = beatsLastTime(lift, set, previous);
  final written = setWritten(set);
  final weight = weightShown(set.weightKg, unit);
  return SheetSquare(
    switch (set.setType) {
      SetType.working => written,
      SetType.warmup => 'W',
      SetType.dropSet || SetType.failure => '${set.setType.marker}$written',
    },
    inHand
        ? SquareState.now
        : !set.isCompleted
        ? SquareState.planned
        : beat
        ? SquareState.beat
        : SquareState.done,
    semanticsLabel: <String>[
      lift.name,
      setName(lift, set),
      if (set.reps > 0) '${set.reps} ${set.reps == 1 ? 'rep' : 'reps'}',
      if (weight.isNotEmpty) '$weight ${unit.suffix}',
      if (set.isCompleted) 'logged' else 'not logged',
      if (beat) 'more than last time',
    ].join(', '),
  );
}

/// The weight the lift is being done at: what is on its next set, or the
/// heaviest once every set is logged. Warm-ups are not what it is done at.
double workingWeight(SessionExercise lift) {
  for (final set in lift.sets) {
    if (!set.isWarmup && !set.isCompleted) return set.weightKg;
  }
  return lift.topSet?.weightKg ?? 0;
}

/// Whether a logged [set] is more than the same set was last time: heavier, or
/// as heavy for more reps. The second set is held against the second set, with
/// warm-ups counted in neither. A set last time did not have has nothing to
/// beat.
bool beatsLastTime(
  SessionExercise lift,
  SessionSet set,
  PreviousPerformance? previous,
) {
  if (previous == null || !set.isCompleted || set.isWarmup) return false;
  final at = lift.sets
      .where((s) => !s.isWarmup)
      .toList()
      .indexWhere((s) => s.id == set.id);
  if (at < 0 || at >= previous.sets.length) return false;
  final last = previous.sets[at];
  final more = set.weightKg - last.weightKg;
  // A gram either way is a pound converted and converted back.
  if (more.abs() > 0.001) return more > 0;
  return set.reps > last.reps;
}

/// What follows [after] once it is logged: the next set not logged on the same
/// lift, then an earlier one that was passed over, then the lifts below, then
/// any left above. Null when the session has nothing left to do.
SetSpot? nextSpot(Session session, {SetSpot? after}) {
  SetSpot? open(SessionExercise lift, {int from = 0}) {
    if (lift.sets.isEmpty) return (lift: lift, set: null);
    for (final set in lift.sets.skip(from)) {
      if (!set.isCompleted) return (lift: lift, set: set);
    }
    return null;
  }

  final lifts = session.exercises;
  final at = after == null
      ? -1
      : lifts.indexWhere((e) => e.id == after.lift.id);
  if (at >= 0) {
    final lift = lifts[at];
    final set = lift.sets.indexWhere((s) => s.id == after?.set?.id);
    final here = open(lift, from: set + 1) ?? open(lift);
    if (here != null) return here;
  }
  for (final lift in <SessionExercise>[
    ...lifts.skip(at + 1),
    if (at > 0) ...lifts.take(at),
  ]) {
    final spot = open(lift);
    if (spot != null) return spot;
  }
  return null;
}

/// The set a lift is taken up at: the first not logged, or else its last.
SetSpot spotOn(SessionExercise lift) => (
  lift: lift,
  set:
      lift.sets.where((s) => !s.isCompleted).firstOrNull ??
      lift.sets.lastOrNull,
);

/// `set 2`, `warm-up`, `drop set`.
String setName(SessionExercise lift, SessionSet set) => switch (set.setType) {
  SetType.working => 'set ${lift.labelFor(set)}',
  SetType.warmup => 'warm-up',
  SetType.dropSet => 'drop set',
  SetType.failure => 'set to failure',
};

/// `Bench press, set 2 of 3`.
String spotLabel(SetSpot spot) {
  final (:lift, :set) = spot;
  if (set == null) return lift.name;
  final numbered = lift.sets.where((s) => s.setType == SetType.working).length;
  final of = set.setType == SetType.working ? ' of $numbered' : '';
  final logged = set.isCompleted ? ', logged' : '';
  return '${lift.name}, ${setName(lift, set)}$of$logged';
}

/// `Next: set 3, 62.5 kg for 8.`, naming the lift when it is a new one.
String nextLine(SetSpot next, MassUnit unit, {required bool sameLift}) {
  final (:lift, :set) = next;
  if (set == null) return 'Next: ${lift.name}.';
  final weight = weightShown(set.weightKg, unit);
  final work = <String>[
    if (weight.isNotEmpty) '$weight ${unit.suffix}',
    if (set.reps > 0) weight.isEmpty ? '${set.reps} reps' : 'for ${set.reps}',
  ].join(' ');
  return 'Next: ${<String>[if (!sameLift) lift.name, setName(lift, set), if (work.isNotEmpty) work].join(', ')}.';
}

/// `Last time, 12 Aug: 60 kg for 10, 8, 8.`
///
/// The weight is said once and then only when it changes, the shorthand every
/// lifting log uses. Four sets, and a count of the rest: past that it is not
/// read between sets, and the whole of it is a press away.
String lastTimeLine(PreviousPerformance previous, MassUnit unit) {
  final parts = <String>[];
  double? last;
  for (final set in previous.sets.take(4)) {
    if (set.weightKg == last || set.weightKg == 0) {
      parts.add('${set.reps}');
    } else {
      parts.add('${Mass.kilograms(set.weightKg).label(unit)} for ${set.reps}');
    }
    last = set.weightKg;
  }
  final more = previous.sets.length - 4;
  final rest = more > 0 ? ' and $more more' : '';
  final on = previous.on;
  return 'Last time, ${on.day} ${_months[on.month - 1]}: '
      '${parts.join(', ')}$rest.';
}

const List<String> _months = <String>[
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
