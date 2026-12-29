import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/stats/presentation/exercise_stats_screen.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/domain/previous_performance.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/feel_choice.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_header.dart';
import 'package:mgk_lift/src/features/tracking/presentation/session_summary_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/summary_lines.dart';
import 'package:mgk_units/mgk_units.dart';

import 'session_driver.dart';

final DateTime _day = DateTime(2026, 8, 6, 18);

Session _finished({
  String name = 'Push',
  List<SessionExercise> exercises = const <SessionExercise>[],
}) => Session(
  id: 'today',
  name: name,
  startedAt: _day,
  endedAt: _day.add(const Duration(minutes: 47)),
  exercises: exercises,
);

SessionSet _set(
  String id,
  int number,
  double kg,
  int reps, {
  SetType type = SetType.working,
  bool done = true,
}) => SessionSet(
  id: id,
  setNumber: number,
  weightKg: kg,
  reps: reps,
  isCompleted: done,
  setType: type,
);

/// The summary as a pushed route, so back has somewhere to land — which is how
/// the app reaches it, and the only way to test that leaving it works.
Widget _pushed(SessionSummaryScreen screen) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: ElevatedButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => screen)),
          child: const Text('Track'),
        ),
      ),
    ),
  ),
);

/// One of the four answers, as a screen reader finds it.
Finder _answer(String label, {bool? selected}) => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.button == true &&
      w.properties.label == label &&
      (selected == null || w.properties.selected == selected),
  description: 'the answer $label, selected: $selected',
);

/// A session of [name] at one weight, [daysAgo] before today's.
Session _bench(
  int daysAgo,
  double kg,
  List<int> reps, {
  String name = 'Barbell Bench Press',
}) => Session(
  id: 'd$daysAgo',
  name: 'Push',
  startedAt: _day.subtract(Duration(days: daysAgo)),
  endedAt: _day.subtract(Duration(days: daysAgo, minutes: -47)),
  exercises: <SessionExercise>[
    SessionExercise(
      id: 'e$daysAgo',
      name: name,
      orderIndex: 0,
      sets: <SessionSet>[
        for (final (i, r) in reps.indexed) _set('$daysAgo-$i', i + 1, kg, r),
      ],
    ),
  ],
);

void main() {
  group('what the summary says', () {
    testWidgets('names the session and reports the four totals', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: <SessionExercise>[
                SessionExercise(
                  id: 'e1',
                  name: 'Barbell Bench Press',
                  orderIndex: 0,
                  sets: <SessionSet>[
                    _set('s1', 1, 60, 10, type: SetType.warmup),
                    _set('s2', 2, 80, 8),
                    _set('s3', 3, 85, 6),
                  ],
                ),
                const SessionExercise(
                  id: 'e2',
                  name: 'Cable Fly',
                  orderIndex: 1,
                ),
                const SessionExercise(
                  id: 'e3',
                  name: 'Cable Tricep Pushdown',
                  orderIndex: 2,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PUSH, DONE'), findsOneWidget);

      // Read off the tiles rather than by searching for the numbers,
      // because each figure has to be checked **against its own label**. A
      // bare `find.text('2')` cannot tell the set count from the second set's
      // row marker, and it is exactly a mismatched label and value — `1410
      // kg3` — that got through this app's tests once already.
      //
      // The volume is 80×8 + 85×6: the warm-up is out, the same as in the
      // running header, so the numbers a lifter watched climb are the ones
      // they land on. It leads, large, and the other three sit under it.
      expect(
        find.descendant(
          of: find.byType(HeroFigure),
          matching: find.textContaining('1,150'),
        ),
        findsOneWidget,
      );
      expect(tester.widget<HeroFigure>(find.byType(HeroFigure)).unit, 'KG');
      expect(
        <String>[
          for (final tile in tester.widgetList<FigureTile>(
            find.byType(FigureTile),
          ))
            '${tile.label} ${tile.figure}',
        ],
        <String>['Time 47:00', 'Sets 2', 'Lifts 3'],
      );
    });

    testWidgets('lists the sets that were logged and marks the warm-ups', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: <SessionExercise>[
                SessionExercise(
                  id: 'e1',
                  name: 'Barbell Bench Press',
                  orderIndex: 0,
                  sets: <SessionSet>[
                    _set('s1', 1, 60, 10, type: SetType.warmup),
                    _set('s2', 2, 85, 6),
                    // Added and never ticked. It did not happen, so a record
                    // of what happened must not list it.
                    _set('s3', 3, 85, 6, done: false),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final line = sheetLines(tester).single;
      // The same `W` the live row carries. Without it the screen contradicts
      // itself: two squares under a tile saying one working set, and no way
      // to tell which was discounted.
      expect(line.squares.map((s) => s.text), <String>['W', '6']);
      expect(line.end, '85 kg');
    });

    testWidgets('says nothing was logged on a movement that was skipped', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: const <SessionExercise>[
                SessionExercise(id: 'e1', name: 'Cable Fly', orderIndex: 0),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // It counted as a movement, so dropping it would leave the count above
      // disagreeing with the list.
      expect(find.text('Cable Fly'), findsOneWidget);
      expect(find.text('not done'), findsOneWidget);
    });
  });

  group('personal bests', () {
    Session bench(double kg, int reps) => _finished(
      exercises: <SessionExercise>[
        SessionExercise(
          id: 'e1',
          name: 'Barbell Bench Press',
          orderIndex: 0,
          sets: <SessionSet>[_set('s1', 1, kg, reps)],
        ),
      ],
    );

    final List<Session> log = <Session>[
      Session(
        id: 'old',
        name: 'Push',
        startedAt: _day.subtract(const Duration(days: 7)),
        endedAt: _day.subtract(const Duration(days: 7, hours: -1)),
        exercises: <SessionExercise>[
          SessionExercise(
            id: 'oe1',
            name: 'Barbell Bench Press',
            orderIndex: 0,
            sets: <SessionSet>[_set('os1', 1, 90, 5)],
          ),
        ],
      ),
    ];

    testWidgets('a new best is said, and stays (13, R7)', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: bench(100, 5),
            log: log,
            onOpenCoach: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New best: Barbell Bench Press'), findsOneWidget);
      // The set that happened, then what it went past. No estimated max: a
      // best is a weight lifted, not one predicted (#3).
      expect(
        find.textContaining('100 kg × 5. Your heaviest yet, past 90 kg.'),
        findsOneWidget,
      );
      expect(find.textContaining('for one'), findsNothing);
      expect(find.byType(CoachMark), findsOneWidget);
    });

    testWidgets('a session that beat nothing says nothing at all', (
      tester,
    ) async {
      // The ordinary session. It is not a failure and must not be dressed as
      // one, and the mark is not there to fill the silence.
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: bench(85, 5),
            log: log,
            onOpenCoach: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('New best'), findsNothing);
      expect(find.textContaining('new bests'), findsNothing);
      expect(find.byType(CoachMark), findsOneWidget);
    });
  });

  group('leaving', () {
    testWidgets('Done pops the summary', (tester) async {
      await tester.pumpWidget(
        _pushed(SessionSummaryScreen(session: _finished())),
      );
      await tester.tap(find.text('Track'));
      await tester.pumpAndSettle();
      expect(find.text('PUSH, DONE'), findsOneWidget);

      await tester.tap(slab('Done'));
      await tester.pumpAndSettle();

      expect(find.text('PUSH, DONE'), findsNothing);
      expect(find.text('Track'), findsOneWidget);
    });

    testWidgets('the mark is absent without a coach', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: SessionSummaryScreen(session: _finished())),
      );
      await tester.pumpAndSettle();

      // Absent rather than inert: there is no coach in an offline build, and
      // a mark that opens nothing is worse than no mark.
      expect(find.byType(CoachMark), findsNothing);
      expect(find.text('Talk it over with your coach'), findsNothing);
    });

    testWidgets('opening the coach leaves the summary first', (tester) async {
      var opened = false;
      await tester.pumpWidget(
        _pushed(
          SessionSummaryScreen(
            session: _finished(),
            onOpenCoach: () => opened = true,
          ),
        ),
      );
      await tester.tap(find.text('Track'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CoachMark));
      await tester.pumpAndSettle();

      // The coach is a sheet over the surface you were on, and its gates
      // redirect rather than refuse. Opening it from on top of the summary
      // would hide both behind a screen the lifter has finished with.
      expect(opened, isTrue);
      expect(find.text('PUSH, DONE'), findsNothing);
    });
  });

  group('finishing routes through it', () {
    late AppDatabase db;
    late DriftSessionRecorder recorder;
    var counter = 0;

    setUp(() {
      counter = 0;
      db = AppDatabase.memory();
      recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++counter}');
    });

    tearDown(() async => db.close());

    Future<Widget> screen({WorkoutLibrary? withLibrary}) async {
      await recorder.start(name: 'Push');
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet('id-3', reps: 5, weightKg: 100);
      await recorder.updateSet('id-3', isCompleted: true);
      final session = await recorder.current();
      return MaterialApp(
        home: ActiveSessionScreen(
          recorder: recorder,
          session: session!,
          library: withLibrary,
        ),
      );
    }

    testWidgets('finishing opens the summary instead of popping', (
      tester,
    ) async {
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await finishSession(tester);

      expect(find.byType(SessionSummaryScreen), findsOneWidget);
      expect(find.text('PUSH, DONE'), findsOneWidget);
      // The session that `finish()` returned, not the one the screen was
      // holding: it has an `endedAt`, so it has a duration and can be compared
      // against the log at all.
      final line = sheetLines(tester).single;
      expect(line.squares.single.text, '5');
      expect(line.end, '100 kg');
    });

    testWidgets('the finished session screen is replaced, not covered', (
      tester,
    ) async {
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await finishSession(tester);

      // Left underneath, it would be a session that no longer exists: its
      // clock would tick and its Finish button would call `finish()` on a
      // recorder with nothing open.
      expect(find.byType(ActiveSessionScreen), findsNothing);
      expect(find.text('In progress'), findsNothing);
    });

    testWidgets('nothing is left to answer on the summary (R4)', (
      tester,
    ) async {
      final library = InMemoryWorkoutLibrary();
      await tester.pumpWidget(await screen(withLibrary: library));
      await tester.pumpAndSettle();

      await finishSession(tester);

      // Asked at Finish, so the summary has one exit and no offer.
      expect(find.text('Save to your workouts'), findsNothing);
      expect(find.text('Name this workout'), findsNothing);
      expect(slab('Done'), findsOneWidget);
    });
  });

  group('against last time', () {
    ChangeOnLast? change(
      List<SessionSet> now,
      List<SessionSet>? last, {
      MassUnit unit = MassUnit.kilograms,
    }) => changeOnLast(
      SessionExercise(id: 'e', name: 'Lift', orderIndex: 0, sets: now),
      last == null
          ? null
          : PreviousPerformance.of(<Session>[
              Session(
                id: 'old',
                name: 'Push',
                startedAt: _day.subtract(const Duration(days: 7)),
                endedAt: _day.subtract(const Duration(days: 7, hours: -1)),
                exercises: <SessionExercise>[
                  SessionExercise(
                    id: 'oe',
                    name: 'Lift',
                    orderIndex: 0,
                    sets: last,
                  ),
                ],
              ),
            ], 'Lift'),
      unit,
    );

    test('the heaviest weight first, then the reps at it', () {
      final last = <SessionSet>[_set('a', 1, 60, 8), _set('b', 2, 60, 7)];
      expect(
        change(<SessionSet>[_set('1', 1, 62.5, 5)], last)!.short,
        '+2.5 kg',
      );
      expect(
        change(<SessionSet>[_set('1', 1, 57.5, 12)], last)!.short,
        '\u22122.5 kg',
      );
      expect(
        change(<SessionSet>[
          _set('1', 1, 60, 8),
          _set('2', 2, 60, 8),
        ], last)!.short,
        '+1 rep',
      );
      expect(
        change(<SessionSet>[
          _set('1', 1, 60, 8),
          _set('2', 2, 60, 5),
        ], last)!.short,
        '\u22122 reps',
      );
      final same = change(last, last)!;
      expect(same.short, 'same');
      expect(same.same, isTrue);
    });

    test('a warm-up counts for nothing', () {
      expect(
        change(
          <SessionSet>[
            _set('w', 1, 80, 5, type: SetType.warmup),
            _set('1', 2, 60, 8),
          ],
          <SessionSet>[_set('a', 1, 60, 8)],
        )!.short,
        'same',
      );
    });

    test('the first time a lift is done has nothing to say', () {
      expect(change(<SessionSet>[_set('1', 1, 60, 8)], null), isNull);
    });

    test('a hold is held against its seconds', () {
      SessionSet hold(int s) =>
          SessionSet(id: 'h$s', setNumber: 1, durationS: s, isCompleted: true);
      expect(
        change(<SessionSet>[hold(50)], <SessionSet>[hold(40)])!.short,
        '+10s',
      );
    });

    testWidgets('a lift that moved is heavy, and one that did not is quiet', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: <SessionExercise>[
                ..._bench(0, 62.5, <int>[8]).exercises,
                ..._bench(1, 20, <int>[8], name: 'Cable Fly').exercises,
                ..._bench(2, 20, <int>[8], name: 'Dips').exercises,
              ],
            ),
            log: <Session>[
              _bench(7, 60, <int>[8]),
              _bench(8, 20, <int>[8], name: 'Cable Fly'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final [bench, fly, dips] = sheetLines(tester);
      expect((bench.end, bench.strong), ('+2.5 kg', true));
      expect(bench.squares.single.state, SquareState.beat);
      expect((fly.end, fly.quietEnd, fly.strong), ('same', true, false));
      expect(fly.squares.single.state, SquareState.done);
      expect((dips.end, dips.under), ('', '20 kg'));
      expect(find.text('VS LAST'), findsOneWidget);
    });
  });

  group('how it felt (decision 0014)', () {
    Future<List<SessionFeel?>> pump(
      WidgetTester tester, {
      Object? failure,
      CoachNote? Function(Session)? noteAfter,
      VoidCallback? onEdit,
    }) async {
      final kept = <SessionFeel?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(),
            noteAfter: noteAfter,
            onEdit: onEdit,
            onFeel: (feel) async {
              if (failure != null) throw failure;
              kept.add(feel);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      return kept;
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(_answer(label));
      await tester.pumpAndSettle();
    }

    testWidgets('one is chosen, changed, and taken back', (tester) async {
      final kept = await pump(tester);
      for (final feel in SessionFeel.values) {
        expect(_answer(feel.label, selected: false), findsOneWidget);
      }

      await press(tester, 'Hard');
      expect(_answer('Hard', selected: true), findsOneWidget);

      await press(tester, 'All out');
      expect(_answer('All out', selected: true), findsOneWidget);
      expect(_answer('Hard', selected: false), findsOneWidget);

      await press(tester, 'All out');
      expect(_answer('All out', selected: false), findsOneWidget);
      expect(kept, <SessionFeel?>[SessionFeel.hard, SessionFeel.allOut, null]);
    });

    testWidgets('the note says at once what the answer changed', (
      tester,
    ) async {
      await pump(
        tester,
        noteAfter: (session) => CoachNote(
          kind: CoachNoteKind.up,
          headline: 'Felt: ${session.feel?.label}',
          detail: 'Detail.',
        ),
      );
      expect(find.text('Felt: null'), findsOneWidget);
      await press(tester, 'All out');
      expect(find.text('Felt: All out'), findsOneWidget);
      await press(tester, 'All out');
      expect(find.text('Felt: null'), findsOneWidget);
    });

    testWidgets('an answer that was not kept is not shown as kept', (
      tester,
    ) async {
      await pump(tester, failure: StateError('disk'));
      await tester.tap(_answer('Easy'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(_answer('Easy', selected: false), findsOneWidget);
      expect(find.text('That was not saved. Try again.'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('a session looked up from the log is not asked about', (
      tester,
    ) async {
      await pump(tester, onEdit: () {});
      expect(find.byType(FeelChoice), findsNothing);
    });

    testWidgets('nor is one with nowhere to keep the answer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: SessionSummaryScreen(session: _finished())),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FeelChoice), findsNothing);
    });

    testWidgets('answered after Finish, it is in the log and the caller is '
        'told', (tester) async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      var n = 0;
      final recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++n}');
      await recorder.start(name: 'Push');
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet('id-3', reps: 5, weightKg: 100);
      await recorder.updateSet('id-3', isCompleted: true);
      final session = await recorder.current();
      var told = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveSessionScreen(
            recorder: recorder,
            session: session!,
            onFeelKept: () => told++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await finishSession(tester);

      await press(tester, 'All out');
      expect(told, 1);
      final log = await DriftSessionHistory(db).all();
      expect(log.single.feel, SessionFeel.allOut);
    });
  });

  group('fits', () {
    for (final (String what, Size size, double scale)
        in const <(String, Size, double)>[
          ('320 by 568', Size(320, 568), 1),
          ('twice the text size', Size(393, 852), 2),
          ('320 by 568 at twice the text size', Size(320, 568), 2),
        ]) {
      testWidgets('$what, and every answer can be reached', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        const names = <String>[
          'Barbell Bench Press',
          'Incline Dumbbell Press',
          'Dumbbell Shoulder Press',
          'Cable Fly',
          'Cable Tricep Pushdown',
        ];
        final kept = <SessionFeel?>[];
        await tester.pumpWidget(
          MaterialApp(
            home: SessionSummaryScreen(
              session: _finished(
                exercises: <SessionExercise>[
                  for (final (i, name) in names.indexed)
                    ..._bench(i, 102.5, <int>[
                      12,
                      11,
                      10,
                      9,
                    ], name: name).exercises,
                ],
              ),
              log: <Session>[
                for (final (i, name) in names.indexed)
                  _bench(i + 7, 100, <int>[12, 11, 10, 9], name: name),
              ],
              coachNote: const CoachNote(
                kind: CoachNoteKind.stalled,
                headline: 'Barbell Bench Press has not moved in 3 sessions',
                detail: 'The set to beat is still 60 kg × 8.',
                ask: 'What should I change?',
              ),
              onAskCoach: (_) {},
              onOpenCoach: () {},
              onFeel: (feel) async => kept.add(feel),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        for (final feel in SessionFeel.values) {
          await tester.ensureVisible(_answer(feel.label));
          await tester.pumpAndSettle();
          await tester.tap(_answer(feel.label));
          await tester.pumpAndSettle();
        }
        expect(kept, SessionFeel.values);
        expect(slab('Done').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group("a movement's name", () {
    testWidgets('opens its stats, with this session counted', (tester) async {
      tester.view
        ..physicalSize = const Size(1179, 5000)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: <SessionExercise>[
                SessionExercise(
                  id: 'e1',
                  name: 'Barbell Bench Press',
                  orderIndex: 0,
                  sets: <SessionSet>[_set('s1', 1, 120, 6)],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Barbell Bench Press'));
      await tester.pumpAndSettle();

      expect(find.byType(ExerciseStatsScreen), findsOneWidget);
      // Its heaviest is the session just finished: it is in the log.
      expect(find.text('Your heaviest, for 6 reps.'), findsOneWidget);
    });

    testWidgets('goes where the caller says, when it says', (tester) async {
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: SessionSummaryScreen(
            session: _finished(
              exercises: <SessionExercise>[
                SessionExercise(
                  id: 'e1',
                  name: 'Barbell Bench Press',
                  orderIndex: 0,
                  sets: <SessionSet>[_set('s1', 1, 120, 6)],
                ),
              ],
            ),
            onOpenMovement: (name) => opened = name,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Barbell Bench Press'));
      await tester.pumpAndSettle();

      expect(opened, 'Barbell Bench Press');
      expect(find.byType(ExerciseStatsScreen), findsNothing);
    });
  });
}
