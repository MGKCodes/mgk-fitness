import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/previous_performance.dart';
import '../domain/session.dart';
import 'session_lines.dart';
import 'today_lines.dart';
import 'today_words.dart';

/// A finished session as rows of the sheet: the reps of every set that was
/// logged, what it was done at, and the change on last time.
///
/// With no lift done before there is no last time to head a column with, and
/// the weight takes it. See [comparesWithLast].
List<SheetLine> finishedLines(
  Session session,
  MassUnit unit, {
  required PreviousPerformance? Function(String lift) previous,
}) {
  final compared = comparesWithLast(session, previous: previous);
  return <SheetLine>[
    for (final lift in session.exercises)
      _line(lift, unit, previous: previous(lift.name), compared: compared),
  ];
}

/// Whether any lift of [session] has a last time to be held against.
bool comparesWithLast(
  Session session, {
  required PreviousPerformance? Function(String lift) previous,
}) => session.exercises.any((e) => previous(e.name) != null);

SheetLine _line(
  SessionExercise lift,
  MassUnit unit, {
  required PreviousPerformance? previous,
  required bool compared,
}) {
  final logged = <SessionSet>[
    for (final s in lift.sets)
      if (s.isCompleted) s,
  ];
  if (logged.isEmpty) {
    return SheetLine(
      id: lift.id,
      name: lift.name,
      squares: const <SheetSquare>[],
      end: 'not done',
      quietEnd: true,
      semanticsLabel: '${lift.name}, not done',
    );
  }
  final weight = weightsDone(lift, unit);
  // A range fills the column by itself, and the change above it or the total
  // at the top says the unit.
  final shown = weight.contains(' to ')
      ? weight.substring(0, weight.length - unit.suffix.length - 1)
      : weight;
  final change = changeOnLast(lift, previous, unit);
  return SheetLine(
    id: lift.id,
    name: lift.name,
    strong: change != null && !change.same,
    end: compared ? change?.short ?? '' : shown,
    quietEnd: change?.same ?? false,
    under: compared && weight.isNotEmpty ? shown : null,
    squares: <SheetSquare>[
      for (final set in logged)
        setSquare(lift, set, unit, inHand: false, previous: previous),
    ],
    semanticsLabel: <String>[
      lift.name,
      if (weight.isNotEmpty) weight,
      countOf(logged.length, 'set'),
      logged.map(setWritten).where((w) => w.isNotEmpty).join(', '),
      ?change?.said,
    ].join(', '),
  );
}

/// `62.5 kg`, or `60 to 65 kg` for a lift done at more than one weight.
/// Empty with no weight on it. Warm-ups are not what it was done at.
String weightsDone(SessionExercise lift, MassUnit unit) {
  final weights = <double>[
    for (final s in lift.workingSets)
      if (s.weightKg > 0) s.weightKg,
  ]..sort();
  if (weights.isEmpty) return '';
  final least = weightShown(weights.first, unit);
  final most = weightShown(weights.last, unit);
  return least == most
      ? '$most ${unit.suffix}'
      : '$least to $most ${unit.suffix}';
}

/// How a lift went against last time: [short] for the sheet, [said] for a
/// screen reader.
typedef ChangeOnLast = ({String short, String said, bool same});

/// The change in the heaviest weight, or at the same weight the change in the
/// reps done at it. Null when there is no last time, or nothing to count.
///
/// Weight first, as a best is a weight lifted (decision 0004): more on the bar
/// for fewer reps is said as more on the bar.
ChangeOnLast? changeOnLast(
  SessionExercise lift,
  PreviousPerformance? previous,
  MassUnit unit,
) {
  final now = lift.workingSets.toList();
  final last = previous?.sets ?? const <SessionSet>[];
  if (now.isEmpty || last.isEmpty) return null;

  double top(List<SessionSet> sets) =>
      sets.map((s) => s.weightKg).reduce((a, b) => a > b ? a : b);
  final kg = top(now);
  final was = top(last);
  // Between the two figures as they are shown, so it is always the difference
  // the lifter can see.
  final moved =
      double.parse(weightOf(Mass.kilograms(kg).displayValue(unit))) -
      double.parse(weightOf(Mass.kilograms(was).displayValue(unit)));
  if (moved.abs() >= 0.05) {
    return _change(moved, '${weightOf(moved.abs())} ${unit.suffix}', 'less');
  }

  int reps(List<SessionSet> sets, {double from = 0}) => sets
      .where((s) => s.weightKg >= from - 0.001)
      .fold(0, (sum, s) => sum + s.reps);
  if (reps(now) == 0 && reps(last) == 0) {
    int seconds(List<SessionSet> sets) =>
        sets.fold(0, (sum, s) => sum + (s.durationS ?? 0));
    if (seconds(now) == 0) return null;
    final longer = seconds(now) - seconds(last);
    return _change(longer, '${longer.abs()}s', 'less');
  }
  var more = reps(now, from: kg) - reps(last, from: was);
  if (more == 0) more = reps(now) - reps(last);
  return _change(more, countOf(more.abs(), 'rep'), 'fewer');
}

ChangeOnLast _change(num by, String amount, String down) => by == 0
    ? (short: 'same', said: 'same as last time', same: true)
    : by > 0
    ? (short: '+$amount', said: '$amount more than last time', same: false)
    : (
        short: '\u2212$amount',
        said: '$amount $down than last time',
        same: false,
      );
