/// The real screens behind the tabs that a lifter trains with (piece L8 of
/// docs/lift-3.0.0.md). Every figure is made up.
///
/// Regenerate, from `apps/mgk_lift`:
///
///     flutter test test/plates/lift_behind.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/stats/presentation/exercise_stats_screen.dart';
import 'package:mgk_lift/src/features/stats/presentation/history_screen.dart';
import 'package:mgk_lift/src/features/tracking/data/exercise_lookup.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/exercise_picker_sheet.dart';
import 'package:mgk_lift/src/features/tracking/presentation/finish_sheet.dart';
import 'package:mgk_lift/src/features/tracking/presentation/resume_or_discard.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_editor_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_library_screen.dart';
import 'package:mgk_units/mgk_units.dart';

import 'plate.dart';

/// Thursday 14 January, the day in the other plates.
final DateTime _now = DateTime(2027, 1, 14, 18, 30);

SessionSet _set(String id, int n, double kg, int reps) => SessionSet(
  id: '$id-$n',
  setNumber: n,
  reps: reps,
  weightKg: kg,
  isCompleted: true,
);

Session _did(
  String name,
  DateTime at,
  Map<String, List<(double, int)>> lifts, {
  int minutes = 52,
}) {
  final id = at.toIso8601String();
  return Session(
    id: id,
    name: name,
    startedAt: at,
    endedAt: at.add(Duration(minutes: minutes)),
    exercises: <SessionExercise>[
      for (final (i, lift) in lifts.entries.indexed)
        SessionExercise(
          id: '$id-$i',
          name: lift.key,
          orderIndex: i,
          sets: <SessionSet>[
            for (final (n, (kg, reps)) in lift.value.indexed)
              _set('$id-$i', n + 1, kg, reps),
          ],
        ),
    ],
  );
}

/// Twelve weeks of a push day, a pull day and a leg day, the bench creeping
/// up with two weeks where it did not.
final List<Session> _log = <Session>[
  for (var week = 0; week < 12; week++) ...<Session>[
    if (week > 0)
      _did(
        'Legs',
        DateTime(2027, 1, 16 - 7 * week, 10),
        <String, List<(double, int)>>{
          'Barbell Back Squat': <(double, int)>[(100, 5), (100, 5), (100, 5)],
          'Leg Press': <(double, int)>[(160, 10), (160, 10), (160, 9)],
        },
        minutes: 61,
      ),
    _did(
      'Pull',
      DateTime(2027, 1, 13 - 7 * week, 18),
      <String, List<(double, int)>>{
        'Barbell Row': <(double, int)>[(70, 8), (70, 8), (70, 7)],
        'Pull-up': <(double, int)>[(0, 9), (0, 8), (0, 7)],
      },
      minutes: 47,
    ),
    _did(
      'Push',
      DateTime(2027, 1, 11 - 7 * week, 18),
      <String, List<(double, int)>>{
        'Barbell Bench Press': <(double, int)>[
          for (final reps in <int>[8, 8, week.isEven ? 7 : 8])
            (
              <double>[
                62.5, 62.5, 60, 60, 57.5, 60, 57.5, 55, 55, 52.5, 55, 50, //
              ][week],
              reps,
            ),
        ],
        'Cable Fly': <(double, int)>[(15, 12), (15, 11), (15, 10)],
      },
    ),
  ],
]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

const Size _tall = Size(393, 1500);

/// The smallest phone with the largest text.
const ({Size size, double text}) _tight = (size: kSmallPhone, text: 2);

Future<void> _draw(
  WidgetTester tester,
  String name,
  Widget child, {
  Size size = kPhone,
  double text = 1,
  Future<void> Function()? then,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  Future<void> settle() async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  await plate(
    tester,
    'behind-$name',
    child,
    size: size,
    drive: (tester) async {
      await settle();
      if (then != null) {
        await then();
        await settle();
      }
    },
  );
}

/// A plain screen that opens [show] over itself.
Widget _under(Future<Object?> Function(BuildContext) show) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: TextButton(
        onPressed: () => show(context),
        child: const Text('open'),
      ),
    ),
  ),
);

HistoryScreen _history(
  List<Session> log, {
  MassUnit unit = MassUnit.kilograms,
}) => HistoryScreen(log: log, now: _now, massUnit: unit, onOpen: (_) {});

ExerciseStatsScreen _lift(
  String name,
  List<Session> log, {
  MassUnit unit = MassUnit.kilograms,
}) => ExerciseStatsScreen(
  name: name,
  log: log,
  catalogue: ExerciseLookup().find(name),
  massUnit: unit,
  now: _now,
  onOpenSession: (_) {},
);

SavedWorkout _workout(
  String id,
  List<(String, int, int?)> lifts, {
  int savedOn = 1,
}) => SavedWorkout(
  id: id,
  name: id,
  movements: <TemplateMovement>[
    for (final (name, sets, reps) in lifts)
      TemplateMovement(name, sets: sets, repTarget: reps),
  ],
  savedAt: DateTime(2026, 12, savedOn),
);

final SavedWorkout _push = _workout('Push', const <(String, int, int?)>[
  ('Barbell Bench Press', 4, 8),
  ('Incline Dumbbell Press', 3, 10),
  ('Dumbbell Shoulder Press', 3, 8),
  ('Cable Fly', 3, 12),
  ('Cable Tricep Pushdown', 3, null),
], savedOn: 3);

InMemoryWorkoutLibrary _library() => InMemoryWorkoutLibrary(<SavedWorkout>[
  _push,
  _workout('Pull', const <(String, int, int?)>[
    ('Barbell Row', 3, 8),
    ('Pull-up', 3, null),
    ('Barbell Curl', 3, 10),
  ], savedOn: 2),
  _workout('Legs', const <(String, int, int?)>[
    ('Barbell Back Squat', 3, 5),
    ('Leg Press', 3, 10),
  ]),
]);

WorkoutLibraryScreen _workouts(WorkoutLibrary library, {String? openAt}) =>
    WorkoutLibraryScreen(
      library: library,
      lookup: ExerciseLookup(),
      log: _log,
      openAt: openAt,
      offerBlank: true,
    );

WorkoutEditorScreen _editor(SavedWorkout workout) => WorkoutEditorScreen(
  library: _library(),
  lookup: ExerciseLookup(),
  workout: workout,
);

void main() {
  group('history', () {
    testWidgets('full', (tester) async {
      await _draw(tester, '1-history-full', _history(_log));
    });
    testWidgets('empty', (tester) async {
      await _draw(tester, '1-history-empty', _history(const <Session>[]));
    });
    testWidgets('small, large text', (tester) async {
      await _draw(
        tester,
        '1-history-small-large-text',
        _history(_log, unit: MassUnit.pounds),
        size: _tight.size,
        text: _tight.text,
      );
    });
  });

  group('a lift', () {
    testWidgets('full', (tester) async {
      await _draw(
        tester,
        '2-lift-full',
        _lift('Barbell Bench Press', _log),
        size: const Size(393, 1700),
      );
    });
    testWidgets('pounds, one screen', (tester) async {
      await _draw(
        tester,
        '2-lift-pounds',
        _lift('Barbell Bench Press', _log, unit: MassUnit.pounds),
      );
    });
    testWidgets('no weight on it', (tester) async {
      await _draw(
        tester,
        '2-lift-unloaded',
        _lift('Pull-up', _log.take(2).toList()),
        size: _tall,
      );
    });
    testWidgets('empty', (tester) async {
      await _draw(
        tester,
        '2-lift-empty',
        _lift('Barbell Bench Press', const <Session>[]),
      );
    });
    testWidgets('small, large text', (tester) async {
      await _draw(
        tester,
        '2-lift-small-large-text',
        _lift('Barbell Bench Press', _log),
        size: _tight.size,
        text: _tight.text,
      );
    });
    testWidgets('small, large text, the whole page', (tester) async {
      await _draw(
        tester,
        '2-lift-small-large-text-page',
        _lift('Barbell Bench Press', _log),
        size: const Size(320, 3400),
        text: _tight.text,
      );
    });
  });

  group('workouts', () {
    testWidgets('full', (tester) async {
      await _draw(tester, '3-workouts-full', _workouts(_library()));
    });
    testWidgets('one open', (tester) async {
      await _draw(
        tester,
        '3-workouts-open',
        _workouts(_library(), openAt: 'Push'),
      );
    });
    testWidgets('more', (tester) async {
      await _draw(
        tester,
        '3-workouts-more',
        _workouts(_library()),
        then: () => tester.tap(find.byTooltip('More for Push')),
      );
    });
    testWidgets('delete', (tester) async {
      await _draw(
        tester,
        '3-workouts-delete',
        _workouts(_library()),
        then: () async {
          await tester.tap(find.byTooltip('More for Push'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Delete'));
        },
      );
    });
    testWidgets('empty', (tester) async {
      await _draw(
        tester,
        '3-workouts-empty',
        _workouts(InMemoryWorkoutLibrary()),
      );
    });
    testWidgets('small, large text', (tester) async {
      await _draw(
        tester,
        '3-workouts-small-large-text',
        _workouts(_library()),
        size: _tight.size,
        text: _tight.text,
      );
    });
    testWidgets('small, large text, open, the whole page', (tester) async {
      await _draw(
        tester,
        '3-workouts-small-large-text-open',
        _workouts(_library(), openAt: 'Push'),
        size: const Size(320, 1900),
        text: _tight.text,
      );
    });
  });

  group('the editor', () {
    testWidgets('full', (tester) async {
      await _draw(tester, '4-editor-full', _editor(_push));
    });
    testWidgets('a lift held', (tester) async {
      TestGesture? held;
      await _draw(
        tester,
        '4-editor-held',
        _editor(_push),
        then: () async {
          held = await tester.startGesture(
            tester.getCenter(find.text('Incline Dumbbell Press')),
          );
          await tester.pump(const Duration(milliseconds: 600));
          await held!.moveBy(const Offset(0, 40));
        },
      );
      await held!.up();
      await tester.pumpAndSettle();
    });
    testWidgets('empty', (tester) async {
      await _draw(
        tester,
        '4-editor-empty',
        _editor(_workout('Push', const <(String, int, int?)>[])),
      );
    });
    testWidgets('small', (tester) async {
      await _draw(tester, '4-editor-small', _editor(_push), size: kSmallPhone);
    });
    testWidgets('small, large text', (tester) async {
      await _draw(
        tester,
        '4-editor-small-large-text',
        _editor(_push),
        size: _tight.size,
        text: _tight.text,
      );
    });
  });

  group('the picker', () {
    Widget picker({String? replacing}) => _under(
      (context) => ExercisePickerSheet.show(
        context,
        lookup: ExerciseLookup(),
        recent: const <String>['Barbell Bench Press', 'Pull-up', 'Sled Push'],
        replacing: replacing,
      ),
    );

    testWidgets('open', (tester) async {
      await _draw(
        tester,
        '5-picker-full',
        picker(),
        then: () async {
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pull-up'));
        },
      );
    });

    testWidgets('filtered, for a swap', (tester) async {
      await _draw(
        tester,
        '5-picker-filtered',
        picker(replacing: 'Cable Fly'),
        then: () async {
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chest'));
          await tester.tap(find.text('Dumbbell'));
        },
      );
    });

    testWidgets('nothing found', (tester) async {
      await _draw(
        tester,
        '5-picker-empty',
        picker(),
        then: () async {
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'Pec zzz');
          await tester.pumpAndSettle();
          await tester.tap(find.textContaining('Add "'));
        },
      );
    });

    testWidgets('small phone, large text', (tester) async {
      await _draw(
        tester,
        '5-picker-small-large-text',
        picker(),
        size: _tight.size,
        text: _tight.text,
        then: () async {
          await tester.tap(find.text('open'));
        },
      );
    });
  });

  group('finishing', () {
    /// Push with dips done in place of the flyes, and a set left over.
    final session = Session(
      id: 'now',
      name: 'Push',
      startedAt: _now.subtract(const Duration(minutes: 50)),
      exercises: <SessionExercise>[
        for (final (i, (name, kg, reps)) in const <(String, double, int)>[
          ('Barbell Bench Press', 62.5, 8),
          ('Incline Dumbbell Press', 22, 10),
          ('Dumbbell Shoulder Press', 18, 8),
          ('Dips', 0, 12),
          ('Cable Tricep Pushdown', 25, 12),
        ].indexed)
          SessionExercise(
            id: 'now-$i',
            name: name,
            orderIndex: i,
            sets: <SessionSet>[
              for (var n = 1; n <= 3; n++)
                SessionSet(
                  id: 'now-$i-$n',
                  setNumber: n,
                  reps: reps,
                  weightKg: kg,
                  isCompleted: i < 4 && !(i == 2 && n == 3),
                ),
            ],
          ),
      ],
    );
    final change = MovementChange.between(_push.movements, session);

    Future<void> sheet(
      WidgetTester tester,
      String name, {
      Session? of,
      SaveOffer? offer,
      ({Size size, double text}) phone = (size: kPhone, text: 1),
      Future<void> Function()? then,
    }) => _draw(
      tester,
      name,
      _under(
        (context) => FinishSheet.show(
          context,
          session: of ?? session,
          massUnit: MassUnit.kilograms,
          offer: offer,
        ),
      ),
      size: phone.size,
      text: phone.text,
      then: () async {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await then?.call();
      },
    );

    testWidgets('a changed workout', (tester) async {
      await sheet(
        tester,
        '6-finish-full',
        offer: UpdateWorkout(workoutName: 'Push', change: change),
      );
    });

    testWidgets('a blank session, being named', (tester) async {
      await sheet(
        tester,
        '6-finish-named',
        of: _log.first,
        offer: const SaveAsWorkout(suggestedName: 'Evening session'),
        then: () => tester.tap(find.byType(Switch)),
      );
    });

    testWidgets('nothing logged', (tester) async {
      await sheet(
        tester,
        '6-finish-empty',
        of: Session(id: 'none', name: 'Push', startedAt: _now),
      );
    });

    testWidgets('small phone, large text', (tester) async {
      await sheet(
        tester,
        '6-finish-small-large-text',
        offer: UpdateWorkout(workoutName: 'Push', change: change),
        phone: _tight,
      );
    });

    testWidgets('small phone, large text, at its foot', (tester) async {
      await sheet(
        tester,
        '6-finish-small-large-text-foot',
        offer: UpdateWorkout(workoutName: 'Push', change: change),
        phone: _tight,
        then: () => tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, -900),
        ),
      );
    });

    for (final (name, phone) in <(String, ({Size size, double text}))>[
      ('6-resume', (size: kPhone, text: 1)),
      ('6-resume-small-large-text', _tight),
    ]) {
      testWidgets(name, (tester) async {
        await _draw(
          tester,
          name,
          _under(
            (context) => askResumeOrDiscard(
              context,
              openName: 'Legs',
              wantedName: 'Push',
            ),
          ),
          size: phone.size,
          text: phone.text,
          then: () => tester.tap(find.text('open')),
        );
      });
    }
  });
}
