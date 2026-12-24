import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/progression.dart';
import '../domain/session.dart';
import '../domain/template_movement.dart';
import 'today_words.dart';

/// A session not started yet, as rows of the sheet.
///
/// The reps in the squares and the weight at the end are the sets the session
/// opens with, read off [OpeningLift.next] and not worked out again here. A
/// lift with no weight behind it has an empty last column.
List<SheetLine> openingLines(List<OpeningLift> lifts, MassUnit unit) =>
    <SheetLine>[for (final lift in lifts) _opening(lift, unit)];

SheetLine _opening(OpeningLift lift, MassUnit unit) {
  final next = lift.next;
  final sets = next.sets;
  final kg = sets.isEmpty ? 0.0 : sets.first.weightKg;
  final reps = sets.isEmpty ? 0 : sets.first.reps;
  final weight = weightShown(kg, unit);

  final from = next.from;
  final up = next.call == ProgressionCall.up && from != null;
  // Taken from the two weights as they are shown, so the mark is always the
  // difference between figures the lifter can see.
  final rise = up
      ? Mass.kilograms(kg).displayValue(unit) - from.displayValue(unit)
      : 0.0;

  return SheetLine(
    name: lift.movement,
    squares: <SheetSquare>[
      for (final s in sets)
        SheetSquare(s.reps > 0 ? '${s.reps}' : '', SquareState.planned),
    ],
    end: weight,
    strong: up,
    mark: rise > 0 ? '+${weightOf(rise)}' : null,
    semanticsLabel: <String>[
      lift.movement,
      reps > 0
          ? '${countOf(sets.length, 'set')} of $reps'
          : countOf(sets.length, 'set'),
      if (weight.isNotEmpty) '$weight ${unit.suffix}',
      if (rise > 0) 'up ${weightOf(rise)} ${unit.suffix}',
    ].join(', '),
  );
}

/// A session under way: what is ticked filled in, the rest outlined, and the
/// weight on the next set to do. Warm-ups are not counted, as nowhere else.
List<SheetLine> openLines(Session session, MassUnit unit) => <SheetLine>[
  for (final e in session.exercises) _open(e, unit),
];

SheetLine _open(SessionExercise exercise, MassUnit unit) {
  final sets = <SessionSet>[
    for (final s in exercise.sets)
      if (!s.isWarmup) s,
  ];
  final left = sets.where((s) => !s.isCompleted);
  final kg = left.isNotEmpty
      ? left.first.weightKg
      : exercise.topSet?.weightKg ?? 0;
  final weight = weightShown(kg, unit);
  return SheetLine(
    name: exercise.name,
    squares: <SheetSquare>[
      for (final s in sets)
        SheetSquare(
          setWritten(s),
          s.isCompleted ? SquareState.done : SquareState.planned,
        ),
    ],
    end: weight,
    semanticsLabel: <String>[
      exercise.name,
      '${sets.length - left.length} of ${countOf(sets.length, 'set')} done',
      if (weight.isNotEmpty) '$weight ${unit.suffix}',
    ].join(', '),
  );
}

/// A finished session: what was done, and the heaviest weight of each lift. A
/// lift nothing was ticked on was not done.
List<SheetLine> doneLines(Session session, MassUnit unit) => <SheetLine>[
  for (final e in session.exercises)
    if (e.workingSets.isNotEmpty) _done(e, unit),
];

SheetLine _done(SessionExercise exercise, MassUnit unit) {
  final sets = exercise.workingSets.toList();
  final weight = weightShown(exercise.topSet?.weightKg ?? 0, unit);
  return SheetLine(
    name: exercise.name,
    squares: <SheetSquare>[
      for (final s in sets) SheetSquare(setWritten(s), SquareState.done),
    ],
    end: weight,
    semanticsLabel: <String>[
      exercise.name,
      '${countOf(sets.length, 'set')} done',
      if (weight.isNotEmpty) '$weight ${unit.suffix}',
    ].join(', '),
  );
}

/// The reps, or a timed set's time.
String setWritten(SessionSet set) {
  if (set.reps > 0) return '${set.reps}';
  final seconds = set.durationS ?? 0;
  if (seconds <= 0) return '';
  if (seconds < 60) return '${seconds}s';
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String weightShown(double kg, MassUnit unit) =>
    kg <= 0 ? '' : weightOf(Mass.kilograms(kg).displayValue(unit));
