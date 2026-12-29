import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/preview/fakes.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/coaching/domain/coach_note.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/planning/domain/session_prescription.dart';
import 'package:mgk_lift/src/features/planning/domain/plan_week.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan.dart';
import 'package:mgk_lift/src/features/planning/domain/standing_plan_store.dart';
import 'package:mgk_lift/src/features/planning/domain/week_of_workouts.dart';
import 'package:mgk_lift/src/features/stats/data/drift_session_history.dart';
import 'package:mgk_lift/src/features/sync/domain/sync_status.dart';
import 'package:mgk_lift/src/features/sync/presentation/backup_scheduler.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/track_surface.dart';
import 'package:mgk_lift/src/features/tracking/presentation/workout_library_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart';

/// Today, the front page: the day by name, its session as a sheet, the button
/// that acts on it, then the week and the last session (decision 0012).
///
/// The day's name, the headings and the buttons are drawn in capitals, so that
/// is how they are found here.
void main() {
  // A Thursday, at half past six.
  final now = DateTime(2026, 10, 1, 18, 30);

  Session finished(
    String name,
    DateTime at, {
    int minutes = 60,
    int sets = 3,
    String id = '',
  }) => Session(
    id: id.isEmpty ? '$name-${at.day}-${at.hour}' : id,
    name: name,
    startedAt: at,
    endedAt: at.add(Duration(minutes: minutes)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e-$name',
        name: 'Barbell Bench Press',
        orderIndex: 0,
        sets: <SessionSet>[
          for (var i = 0; i < sets; i++)
            SessionSet(
              id: 's-$name-$i',
              setNumber: i + 1,
              reps: 5,
              weightKg: 80,
              isCompleted: true,
            ),
        ],
      ),
    ],
  );

  // Upper on Monday and Thursday, Lower on Tuesday and Friday.
  StandingPlan plan() => const StandingPlan(
    id: 'p',
    name: 'Upper / Lower',
    dayOrder: <String>['Upper', 'Lower', 'Upper', 'Lower'],
    weekdays: <int>[
      DateTime.monday,
      DateTime.tuesday,
      DateTime.thursday,
      DateTime.friday,
    ],
    slots: <String, List<MovementSlot>>{
      'Upper': <MovementSlot>[
        MovementSlot(
          id: 'a',
          role: 'horizontal press',
          movement: 'Barbell Bench Press',
          sets: 4,
          reps: 6,
          lastTopKg: 85,
          lastTopReps: 6,
        ),
        MovementSlot(
          id: 'b',
          role: 'vertical pull',
          movement: 'Lat Pulldown',
          sets: 3,
          reps: 10,
        ),
      ],
      'Lower': <MovementSlot>[
        MovementSlot(
          id: 'c',
          role: 'squat',
          movement: 'Barbell Back Squat',
          sets: 4,
          reps: 5,
        ),
      ],
    },
  );

  /// A day of the week strip, by what it says to a screen reader.
  Finder day(String label) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  );

  SetSheet sheet(WidgetTester tester) =>
      tester.widget<SetSheet>(find.byType(SetSheet));

  Future<void> pump(
    WidgetTester tester, {
    DateTime? today,
    List<Session> log = const <Session>[],
    Session? openSession,
    StandingPlan? plan,
    String? movedDay,
    VoidCallback? onStartSession,
    VoidCallback? onOpenLibrary,
    ValueChanged<String>? onStartPlanned,
    ValueChanged<Session>? onOpenSession,
    VoidCallback? onOpenPlan,
    bool isSignedIn = false,
  }) async {
    // A phone, so every card is on screen and tappable.
    tester.view.physicalSize = const Size(430 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackSurface(
            today: today ?? now,
            log: log,
            openSession: openSession,
            plan: plan,
            movedDay: movedDay,
            onStartSession: onStartSession,
            onOpenLibrary: onOpenLibrary,
            onStartPlanned: onStartPlanned,
            onOpenSession: onOpenSession,
            onOpenPlan: onOpenPlan,
            isSignedIn: isSignedIn,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('over the photograph', () {
    testWidgets('the date, and nothing about a week with no plan', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('THU 1 OCT'), findsOneWidget);
      expect(find.text('LIFT'), findsOneWidget);
      expect(find.textContaining('SESSION 1 OF'), findsNothing);
    });

    testWidgets('which of the planned sessions this one is', (tester) async {
      await pump(
        tester,
        plan: plan(),
        log: <Session>[
          finished('Upper', DateTime(2026, 9, 28, 18)),
          // Last week's, and one that is not the plan's: neither counts.
          finished('Lower', DateTime(2026, 9, 25, 18)),
          finished('Arms', DateTime(2026, 9, 30, 18)),
        ],
        onStartPlanned: (_) {},
      );
      expect(find.text('SESSION 2 OF 4'), findsOneWidget);
    });

    testWidgets('done, it is the number it was', (tester) async {
      await pump(
        tester,
        plan: plan(),
        log: <Session>[
          finished('Upper', DateTime(2026, 9, 28, 18)),
          finished('Lower', DateTime(2026, 9, 29, 18)),
          finished('Upper', DateTime(2026, 10, 1, 17)),
        ],
      );
      expect(find.text('SESSION 3 OF 4'), findsOneWidget);
    });

    testWidgets('not said when it would not be true', (tester) async {
      // Four done by Thursday, with Thursday's still to do: not 5 of 4.
      await pump(
        tester,
        plan: plan(),
        log: <Session>[
          finished('Upper', DateTime(2026, 9, 28, 7)),
          finished('Lower', DateTime(2026, 9, 28, 18)),
          finished('Upper', DateTime(2026, 9, 29, 18)),
          finished('Lower', DateTime(2026, 9, 30, 18)),
        ],
        onStartPlanned: (_) {},
      );
      expect(find.text('UPPER'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^SESSION \d')), findsNothing);

      // A session open that the plan knows nothing about.
      await pump(
        tester,
        plan: plan(),
        openSession: Session(id: 'o', name: 'Arms', startedAt: now),
      );
      expect(find.textContaining(RegExp(r'^SESSION \d')), findsNothing);
    });
  });

  group('Today, with no plan', () {
    testWidgets('nothing logged ever: ready, and Start a session', (
      tester,
    ) async {
      await pump(tester, onOpenLibrary: () {});
      expect(find.text('Ready when you are.'), findsOneWidget);
      expect(find.text('START A SESSION'), findsOneWidget);
    });

    testWidgets('signed out, it promises no backup', (tester) async {
      // A new install is signed out, and its sessions stay on the phone until
      // somebody signs in. This used to say "and backs up when you are back"
      // to everybody, a line after the coach had just said the opposite.
      await pump(tester, onOpenLibrary: () {});
      expect(
        find.text('Log a session set by set. It works with no signal.'),
        findsOneWidget,
      );
      expect(find.textContaining('backs up'), findsNothing);
    });

    testWidgets('signed in, it says the session backs up', (tester) async {
      await pump(tester, onOpenLibrary: () {}, isSignedIn: true);
      expect(
        find.text(
          'Log a session set by set. It works with no signal and backs up '
          'when you are back.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Start a session opens the workouts, not a blank session', (
      tester,
    ) async {
      var library = 0;
      var blank = 0;
      await pump(
        tester,
        log: <Session>[finished('Push', DateTime(2026, 9, 29, 18))],
        onOpenLibrary: () => library++,
        onStartSession: () => blank++,
      );
      expect(find.text('LIFT'), findsOneWidget);
      expect(find.text('No session yet today.'), findsOneWidget);
      expect(find.text('Pick a workout, or start blank.'), findsOneWidget);

      await tester.tap(find.text('START A SESSION'));
      expect(library, 1);
      expect(blank, 0);
    });

    testWidgets('with no library, it starts a blank one', (tester) async {
      var blank = 0;
      await pump(
        tester,
        log: <Session>[finished('Push', DateTime(2026, 9, 29, 18))],
        onStartSession: () => blank++,
      );
      expect(find.text('Add lifts as you go.'), findsOneWidget);
      await tester.tap(find.text('START A SESSION'));
      expect(blank, 1);
    });

    testWidgets('trained today: the session, and Start another', (
      tester,
    ) async {
      await pump(
        tester,
        log: <Session>[
          finished('Push', DateTime(2026, 10, 1, 7), minutes: 62, sets: 7),
        ],
        onOpenLibrary: () {},
      );
      expect(find.text('PUSH'), findsOneWidget);
      expect(find.text('Done at 8:02am. 1h 02m. 7 sets.'), findsOneWidget);
      expect(find.text('START ANOTHER SESSION'), findsOneWidget);
      // What was done, every square filled.
      final line = sheet(tester).lines.single;
      expect(line.name, 'Barbell Bench Press');
      expect(line.squares.map((q) => q.text), everyElement('5'));
      expect(line.squares.map((q) => q.state), <SquareState>[
        for (var i = 0; i < 7; i++) SquareState.done,
      ]);
      expect(line.end, '80');
      // The day above is already showing it.
      expect(find.text('LAST SESSION'), findsNothing);
    });
  });

  group('Today, with a plan', () {
    testWidgets('a training day: its name, its sheet, and its own button', (
      tester,
    ) async {
      String? started;
      await pump(
        tester,
        plan: plan(),
        onStartPlanned: (day) => started = day,
        onOpenLibrary: () {},
      );
      expect(find.text('UPPER'), findsOneWidget);
      expect(find.text('2 lifts. 7 sets.'), findsOneWidget);
      // The movements are on the page since 3.0.0, which ends TR5's count.
      final lines = sheet(tester).lines;
      expect(lines.map((l) => l.name), <String>[
        'Barbell Bench Press',
        'Lat Pulldown',
      ]);
      expect(lines.first.squares.map((q) => q.text), <String>[
        '6',
        '6',
        '6',
        '6',
      ]);
      expect(lines.first.squares.first.state, SquareState.planned);

      await tester.tap(find.text('START SESSION'));
      expect(started, 'Upper');
    });

    testWidgets('Start something else opens the workouts', (tester) async {
      var library = 0;
      await pump(
        tester,
        plan: plan(),
        onStartPlanned: (_) {},
        onOpenLibrary: () => library++,
      );
      await tester.tap(find.text('Start something else'));
      expect(library, 1);
    });

    testWidgets('a day brought forward says where it came from', (
      tester,
    ) async {
      await pump(
        tester,
        // A Wednesday, which the plan rests on.
        today: DateTime(2026, 9, 30, 18),
        plan: plan(),
        movedDay: 'Lower',
        onStartPlanned: (_) {},
      );
      expect(find.text('LOWER'), findsOneWidget);
      expect(find.text('1 lift. 4 sets. Moved from Tuesday.'), findsOneWidget);
    });

    testWidgets('a rest day: what is next, and no start pushed', (
      tester,
    ) async {
      var library = 0;
      await pump(
        tester,
        today: DateTime(2026, 9, 30, 18),
        plan: plan(),
        onStartPlanned: (_) {},
        onOpenLibrary: () => library++,
      );
      expect(find.text('REST'), findsOneWidget);
      // Said once: the week leaves it to the day above.
      expect(find.text('Next: Upper on Thursday.'), findsOneWidget);
      expect(find.byType(SetSheet), findsNothing);
      expect(find.text('START A SESSION'), findsNothing);
      // Offered as an outline: nothing on a rest day is the thing to press.
      expect(
        tester.widgetList<SlabButton>(find.byType(SlabButton)).single.filled,
        isFalse,
      );

      await tester.tap(find.text('START A SESSION ANYWAY'));
      expect(library, 1);
    });

    testWidgets('done already: it does not offer the same day again', (
      tester,
    ) async {
      await pump(
        tester,
        plan: plan(),
        log: <Session>[finished('Upper', DateTime(2026, 10, 1, 17))],
        onStartPlanned: (_) {},
        onOpenLibrary: () {},
      );
      expect(find.text('START SESSION'), findsNothing);
      expect(find.text('START ANOTHER SESSION'), findsOneWidget);
    });
  });

  group('Today, with a session open', () {
    Session open(DateTime startedAt) => Session(
      id: 'open',
      name: 'Push',
      startedAt: startedAt,
      exercises: const <SessionExercise>[
        SessionExercise(
          id: 'e',
          name: 'Barbell Bench Press',
          orderIndex: 0,
          sets: <SessionSet>[
            SessionSet(id: 's1', setNumber: 1, isCompleted: true),
            SessionSet(id: 's2', setNumber: 2, isCompleted: true),
            SessionSet(id: 's3', setNumber: 3),
          ],
        ),
      ],
    );

    testWidgets('says what it is and how far in, and resumes', (tester) async {
      var resumed = 0;
      var library = 0;
      await pump(
        tester,
        openSession: open(DateTime(2026, 10, 1, 17, 56)),
        onStartSession: () => resumed++,
        onOpenLibrary: () => library++,
      );
      expect(find.text('PUSH'), findsOneWidget);
      expect(find.text('2 sets in. 1 lift. Started 5:56pm.'), findsOneWidget);
      expect(
        sheet(tester).lines.single.squares.map((q) => q.state),
        <SquareState>[SquareState.done, SquareState.done, SquareState.planned],
      );

      // Resuming beats starting, plan or no plan.
      expect(find.text('START A SESSION'), findsNothing);
      await tester.tap(find.text('RESUME SESSION'));
      expect(resumed, 1);
      expect(library, 0);
    });

    testWidgets('left open on another day, it says so', (tester) async {
      await pump(
        tester,
        openSession: open(DateTime(2026, 9, 30, 19)),
        onStartSession: () {},
      );
      expect(
        find.text('Left open yesterday. 2 sets in. 1 lift.'),
        findsOneWidget,
      );
      expect(find.text('RESUME SESSION'), findsOneWidget);
    });

    testWidgets('it beats a planned day', (tester) async {
      await pump(
        tester,
        plan: plan(),
        openSession: open(DateTime(2026, 10, 1, 17, 56)),
        onStartSession: () {},
        onStartPlanned: (_) {},
      );
      expect(find.text('START SESSION'), findsNothing);
      expect(find.text('RESUME SESSION'), findsOneWidget);
    });
  });

  group('This week', () {
    testWidgets('counts sessions and time since Monday, not volume', (
      tester,
    ) async {
      await pump(
        tester,
        log: <Session>[
          // Monday and Wednesday of this week, and one from the week before.
          finished('Pull', DateTime(2026, 9, 28, 18, 30), minutes: 54),
          finished('Push', DateTime(2026, 9, 30, 7, 15), minutes: 62),
          finished('Legs', DateTime(2026, 9, 26, 10), minutes: 90),
        ],
      );
      expect(find.text('THIS WEEK'), findsOneWidget);
      expect(find.text('SESSIONS'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('TIME'), findsOneWidget);
      expect(find.text('1h 56m'), findsOneWidget);
      expect(find.textContaining('kg'), findsNothing);

      // When, on the day it happened.
      expect(find.text('6:30\npm'), findsOneWidget);
      expect(find.text('7:15\nam'), findsOneWidget);
      expect(day('Monday, trained at 6:30pm'), findsOneWidget);
      expect(day('Thursday, today'), findsOneWidget);
    });

    testWidgets('a phone on the 24-hour clock reads 18:30', (tester) async {
      tester.view.physicalSize = const Size(430 * 3, 1400 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
          home: Scaffold(
            body: TrackSurface(
              today: now,
              log: <Session>[finished('Pull', DateTime(2026, 9, 28, 18, 30))],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('18:30'), findsOneWidget);
      expect(find.text('Mon 28 Sep, 18:30'), findsOneWidget);
    });

    testWidgets('two sessions in a day are said as two', (tester) async {
      await pump(
        tester,
        log: <Session>[
          finished('Push', DateTime(2026, 9, 29, 7)),
          finished('Pull', DateTime(2026, 9, 29, 18)),
        ],
      );
      expect(day('Tuesday, 2 sessions, the first at 7:00am'), findsOneWidget);
      // In the day's square, and in the week's count.
      expect(find.text('2'), findsNWidgets(2));
    });

    testWidgets('an empty week says "None" rather than zeroes', (
      tester,
    ) async {
      // A nought on day one reads as a scoreboard somebody is already losing.
      await pump(tester);
      expect(find.text('THIS WEEK'), findsOneWidget);
      expect(find.text('None'), findsNWidgets(2));
      expect(find.text('—'), findsNothing);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('with a plan: of how many, what is next, and the way to it', (
      tester,
    ) async {
      var opened = 0;
      await pump(
        tester,
        plan: plan(),
        log: <Session>[finished('Upper', DateTime(2026, 9, 28, 18))],
        onStartPlanned: (_) {},
        onOpenPlan: () => opened++,
      );
      expect(find.text('1 of 4'), findsOneWidget);
      expect(find.text('Next: Lower on Friday.'), findsOneWidget);
      expect(day('Tuesday, planned'), findsOneWidget);

      await tester.tap(find.text('THIS WEEK'));
      expect(opened, 1);
    });

    testWidgets('a session outside the plan is not one of its four', (
      tester,
    ) async {
      final log = <Session>[
        finished('Arms', DateTime(2026, 9, 29, 7)),
        finished('Upper', DateTime(2026, 9, 28, 18)),
      ];
      await pump(tester, plan: plan(), log: log);
      expect(find.text('1 of 4'), findsOneWidget);
      // It happened, so its day is lifted all the same.
      expect(day('Tuesday, trained at 7:00am'), findsOneWidget);
      // What Plan says of the same week.
      expect(PlanWeek(plan(), log, now).done, 1);
    });

    testWidgets('five of four is four of four', (tester) async {
      await pump(
        tester,
        plan: plan(),
        log: <Session>[
          for (var i = 0; i < 5; i++)
            finished('Upper', DateTime(2026, 9, 28, 8 + i)),
        ],
      );
      expect(find.text('4 of 4'), findsOneWidget);
    });

    testWidgets('without a plan it goes nowhere', (tester) async {
      var opened = 0;
      await pump(
        tester,
        log: <Session>[finished('Push', DateTime(2026, 9, 28, 18))],
        onOpenPlan: () => opened++,
      );
      await tester.tap(find.text('THIS WEEK'));
      expect(opened, 0);
    });
  });

  group('Last session', () {
    testWidgets('its name, when, how long, and no volume', (tester) async {
      Session? opened;
      final push = finished(
        'Push',
        DateTime(2026, 9, 30, 18, 30),
        minutes: 62,
        sets: 7,
      );
      await pump(
        tester,
        log: <Session>[finished('Pull', DateTime(2026, 9, 28, 18)), push],
        onOpenSession: (s) => opened = s,
      );
      expect(find.text('LAST SESSION'), findsOneWidget);
      expect(find.text('Push'), findsOneWidget);
      expect(find.text('Wed 30 Sep, 6:30pm'), findsOneWidget);
      expect(find.text('1h 02m'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('LENGTH'), findsOneWidget);
      expect(find.text('LIFTS'), findsOneWidget);
      expect(find.text('VOLUME'), findsNothing);

      await tester.tap(find.text('Push'));
      expect(opened, push);
    });

    testWidgets('before there is one, says what will be here', (tester) async {
      await pump(tester);
      expect(
        find.text('Your latest session lands here, with how long it took.'),
        findsOneWidget,
      );
    });
  });

  group('the weight on the sheet', () {
    const bench = 'Barbell Bench Press';
    const squat = 'Barbell Back Squat';
    const dips = 'Dips';

    Session did(DateTime at, List<(String, double, List<int>)> work) => Session(
      id: 'd-$at',
      name: 'Push',
      startedAt: at,
      endedAt: at.add(const Duration(hours: 1)),
      exercises: <SessionExercise>[
        for (final (i, (name, kg, reps)) in work.indexed)
          SessionExercise(
            id: 'e-$at-$i',
            name: name,
            orderIndex: i,
            sets: <SessionSet>[
              for (final (n, r) in reps.indexed)
                SessionSet(
                  id: 's-$at-$i-$n',
                  setNumber: n + 1,
                  reps: r,
                  weightKg: kg,
                  isCompleted: true,
                ),
            ],
          ),
      ],
    );

    // The clock's own day: a session started from a workout reads its weights
    // at the real time, whatever day the shell was told it is.
    final real = DateTime.now();

    // Bench landed every set, squat fell short, dips never done.
    final log = <Session>[
      did(
        real.subtract(const Duration(days: 14)),
        <(String, double, List<int>)>[
          (bench, 57.5, <int>[8, 8, 8]),
        ],
      ),
      did(real.subtract(const Duration(days: 7)), <(String, double, List<int>)>[
        (bench, 60, <int>[8, 8, 8]),
        (squat, 100, <int>[5, 5, 3]),
      ]),
    ];
    final workout = SavedWorkout(
      id: 'w',
      name: 'Push',
      movements: const <TemplateMovement>[
        TemplateMovement(bench, sets: 3, repTarget: 8),
        TemplateMovement(squat, sets: 3, repTarget: 5),
        TemplateMovement(dips, sets: 2, repTarget: 10),
      ],
      savedAt: DateTime(2026, 9),
    );

    Future<InMemorySessionRecorder> pumpPlanned(
      WidgetTester tester, {
      required bool asWorkout,
    }) async {
      tester.view.physicalSize = const Size(430 * 3, 1400 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final recorder = InMemorySessionRecorder();
      final week = weekOfWorkouts(
        id: 'plan',
        byWeekday: <int, SavedWorkout>{real.weekday: workout},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LiftShell(
            recorder: recorder,
            history: FakeHistory(log),
            library: InMemoryWorkoutLibrary(
              asWorkout ? <SavedWorkout>[workout] : const <SavedWorkout>[],
            ),
            plans: InMemoryStandingPlanStore(week),
            today: real,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return recorder;
    }

    // The two ways a planned day starts: as its saved workout, and as the
    // plan's own slots.
    for (final asWorkout in <bool>[true, false]) {
      testWidgets('is the one the session opens with, '
          '${asWorkout ? 'from a workout' : 'from the plan alone'}', (
        tester,
      ) async {
        final recorder = await pumpPlanned(tester, asWorkout: asWorkout);
        final lines = sheet(tester).lines;

        // Up on last time: marked, and in the black cut.
        expect(lines[0].end, '62.5');
        expect(lines[0].mark, '+2.5');
        expect(lines[0].strong, isTrue);
        // Held: the weight, and nothing said about it.
        expect(lines[1].end, '100');
        expect(lines[1].mark, isNull);
        expect(lines[1].strong, isFalse);
        // Never lifted: no weight invented.
        expect(lines[2].end, isEmpty);
        expect(lines[2].squares.map((q) => q.text), <String>['10', '10']);
        expect(find.text('+2.5'), findsOneWidget);

        await tester.tap(find.text('START SESSION'));
        await tester.pumpAndSettle();
        final opened = (await recorder.current())!;
        for (final (i, e) in opened.exercises.indexed) {
          expect(e.name, lines[i].name);
          expect(e.sets, hasLength(lines[i].squares.length));
          for (final (n, set) in e.sets.indexed) {
            expect('${set.reps}', lines[i].squares[n].text);
            expect(
              set.weightKg,
              lines[i].end.isEmpty ? 0 : double.parse(lines[i].end),
            );
          }
        }
      });
    }

    testWidgets('in pounds, the mark is the gap between the figures shown', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrackSurface(
            today: now,
            plan: plan(),
            massUnit: MassUnit.pounds,
            opensWith: (_) => SessionPrescription.openings(
              const <MovementSlot>[
                MovementSlot(
                  id: 'a',
                  role: 'press',
                  movement: bench,
                  sets: 3,
                  reps: 8,
                ),
              ],
              log: <Session>[
                did(DateTime(2026, 9, 24), <(String, double, List<int>)>[
                  (bench, 135 * kilogramsPerPound, <int>[8, 8, 8]),
                ]),
              ],
              now: now,
              unit: MassUnit.pounds,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(sheet(tester).endHeader, 'lb');
      expect(sheet(tester).lines.single.end, '140');
      expect(sheet(tester).lines.single.mark, '+5');
    });
  });

  group("the coach's note", () {
    const note = CoachNote(
      kind: CoachNoteKind.stalled,
      headline: 'Bench has not moved in 3 sessions',
      detail: 'The set to beat is still 60 kg × 8.',
      ask: 'What should I change?',
    );

    Future<void> pumpNote(
      WidgetTester tester, {
      CoachNote? Function(String day)? noteFor,
      ValueChanged<String>? onAsk,
      Session? open,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TrackSurface(
            today: now,
            plan: plan(),
            openSession: open,
            noteFor: noteFor,
            onAskCoach: onAsk,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('is all there, and pressing it sends its question', (
      tester,
    ) async {
      final asked = <String>[];
      final days = <String>[];
      await pumpNote(
        tester,
        noteFor: (day) {
          days.add(day);
          return note;
        },
        onAsk: asked.add,
      );
      expect(days, contains('Upper'));
      expect(find.textContaining(note.headline), findsOneWidget);
      expect(find.textContaining(note.detail), findsOneWidget);
      // Written out, because it is exactly what is sent (decision 0011).
      expect(find.textContaining(note.ask!), findsOneWidget);

      await tester.ensureVisible(find.byType(CoachFrame));
      await tester.tap(find.byType(CoachFrame));
      expect(asked, <String>[note.ask!]);
    });

    testWidgets('with nobody to ask it is a statement', (tester) async {
      await pumpNote(tester, noteFor: (_) => note);
      expect(tester.widget<CoachFrame>(find.byType(CoachFrame)).onTap, isNull);
      expect(find.textContaining(note.ask!), findsNothing);
    });

    testWidgets('none without a noteFor, and none on an open session', (
      tester,
    ) async {
      await pumpNote(tester);
      expect(find.byType(CoachFrame), findsNothing);
      await pumpNote(
        tester,
        noteFor: (_) => note,
        open: Session(id: 'o', name: 'Upper', startedAt: now),
      );
      expect(find.byType(CoachFrame), findsNothing);
    });
  });

  group('on a phone', () {
    const five = <MovementSlot>[
      MovementSlot(
        id: '1',
        role: 'r',
        movement: 'Barbell Bench Press',
        sets: 3,
        reps: 8,
      ),
      MovementSlot(
        id: '2',
        role: 'r',
        movement: 'Incline Dumbbell Press',
        sets: 3,
        reps: 10,
      ),
      MovementSlot(
        id: '3',
        role: 'r',
        movement: 'Dumbbell Shoulder Press',
        sets: 3,
        reps: 8,
      ),
      MovementSlot(
        id: '4',
        role: 'r',
        movement: 'Cable Fly',
        sets: 3,
        reps: 12,
      ),
      MovementSlot(
        id: '5',
        role: 'r',
        movement: 'Triceps Pushdown',
        sets: 3,
        reps: 12,
      ),
    ];
    const pushDay = StandingPlan(
      id: 'p',
      name: 'Push',
      dayOrder: <String>['Push'],
      weekdays: <int>[DateTime.thursday],
      slots: <String, List<MovementSlot>>{'Push': five},
    );
    final log = <Session>[
      finished('Push', DateTime(2026, 9, 24, 18)),
      finished('Pull', DateTime(2026, 9, 28, 22, 45)),
      finished('Pull', DateTime(2026, 9, 30, 10, 45)),
    ];
    const note = CoachNote(
      kind: CoachNoteKind.up,
      headline: 'Barbell Bench Press goes up today',
      detail: '82.5 kg, from 80 kg. You got all 3 sets of 8 last time.',
    );

    // The insets a real phone and the shell's tab bar put on it.
    Future<void> pumpPhone(
      WidgetTester tester, {
      required Size size,
      required EdgeInsets inset,
      double scale = 1,
      StandingPlan? plan = pushDay,
      List<Session>? sessions,
      BackupStatus? backup,
    }) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: inset,
              textScaler: TextScaler.linear(scale),
            ),
            child: TrackSurface(
              today: now,
              plan: plan,
              log: sessions ?? log,
              opensWith: (day) => SessionPrescription.openings(
                plan?.slots[day] ?? const <MovementSlot>[],
                log: sessions ?? log,
                now: now,
              ),
              noteFor: (_) => note,
              backup: backup,
              onBackupAction: (_) {},
              onStartPlanned: (_) {},
              onOpenLibrary: () {},
              onOpenPlan: () {},
              onOpenSession: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('five lifts, the note and both starts, without scrolling', (
      tester,
    ) async {
      await loadInter();
      const inset = EdgeInsets.only(top: 59, bottom: 92);
      await pumpPhone(tester, size: const Size(393, 852), inset: inset);
      expect(
        tester.getTopLeft(find.text('PUSH')).dy,
        greaterThan(tester.getBottomLeft(find.text('THU 1 OCT')).dy),
      );
      expect(find.byType(CoachFrame), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Start something else')).dy,
        lessThanOrEqualTo(852 - inset.bottom),
      );
      // And the last of the page clears the tabs once scrolled to.
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('LENGTH')).dy,
        lessThan(852 - inset.bottom),
      );
    });

    for (final (what, size, scale) in <(String, Size, double)>[
      ('320 by 568', const Size(320, 568), 1),
      ('twice the text size', const Size(393, 852), 2),
      ('320 by 568 at twice the text size', const Size(320, 568), 2),
    ]) {
      const inset = EdgeInsets.only(top: 20, bottom: 78);

      testWidgets('nothing overflows at $what, planned', (tester) async {
        await loadInter();
        await pumpPhone(
          tester,
          size: size,
          inset: inset,
          scale: scale,
          backup: const BackupStatus(
            state: BackupState.failed,
            pending: SyncPending(workouts: 2, lastSyncedAt: null),
          ),
        );
        expect(find.text('Backup failed'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('nothing overflows at $what, done', (tester) async {
        await loadInter();
        await pumpPhone(
          tester,
          size: size,
          inset: inset,
          scale: scale,
          sessions: <Session>[
            ...log,
            finished('Push', DateTime(2026, 10, 1, 17)),
          ],
        );
        expect(find.text('START ANOTHER SESSION'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a long name is drawn smaller, then on two lines, whole', (
      tester,
    ) async {
      await loadInter();
      Future<Text> named(String name) async {
        await pumpPhone(
          tester,
          size: const Size(393, 852),
          inset: EdgeInsets.zero,
          plan: StandingPlan(
            id: 'p',
            name: 'P',
            dayOrder: <String>[name],
            weekdays: const <int>[DateTime.thursday],
            slots: <String, List<MovementSlot>>{name: five},
          ),
        );
        return tester.widget<Text>(find.text(name.toUpperCase()));
      }

      expect((await named('Push')).style!.fontSize, 100);
      final upper = await named('Upper body');
      expect(upper.maxLines, 1);
      expect(upper.style!.fontSize, inInclusiveRange(40, 99));
      const long = 'Chest, shoulders and arms';
      final two = await named(long);
      expect(two.maxLines, 2);
      expect(
        tester
            .renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(long.toUpperCase()),
                matching: find.byType(RichText),
              ),
            )
            .didExceedMaxLines,
        isFalse,
      );
    });
  });

  testWidgets('the saved workouts are not on Track any more (TR3)', (
    tester,
  ) async {
    await pump(tester, onOpenLibrary: () {});
    expect(find.text('YOUR WORKOUTS'), findsNothing);
    expect(find.text('START FROM ONE OF THESE'), findsNothing);
    expect(find.text('See all'), findsNothing);
  });

  group('in the shell', () {
    late AppDatabase db;

    setUp(() => db = AppDatabase.memory());
    tearDown(() async => db.close());

    Future<void> pumpShell(
      WidgetTester tester,
      InMemoryWorkoutLibrary library,
    ) async {
      tester.view.physicalSize = const Size(430 * 3, 1400 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var n = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: LiftShell(
            recorder: DriftSessionRecorder(db, idFactory: () => 'r-${++n}'),
            history: DriftSessionHistory(db),
            library: library,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Start a session, then a saved workout: two taps', (
      tester,
    ) async {
      final library = InMemoryWorkoutLibrary();
      await library.save(
        name: 'Push',
        movements: const <TemplateMovement>[
          TemplateMovement('Barbell Bench Press'),
          TemplateMovement('Cable Fly'),
        ],
      );
      await pumpShell(tester, library);

      await tester.tap(find.text('START A SESSION'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutLibraryScreen), findsOneWidget);
      expect(find.text('BLANK SESSION'), findsOneWidget);

      await tester.tap(find.widgetWithText(SlabTag, 'START'));
      await tester.pumpAndSettle();
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(find.text('Cable Fly'), findsOneWidget);
    });

    testWidgets('Start a session, then Blank session: an empty one', (
      tester,
    ) async {
      await pumpShell(tester, InMemoryWorkoutLibrary());

      await tester.tap(find.text('START A SESSION'));
      await tester.pumpAndSettle();
      // Nothing saved, so the three starters are under the blank row.
      expect(find.text('Full Body'), findsOneWidget);

      await tester.tap(find.text('BLANK SESSION'));
      await tester.pumpAndSettle();
      expect(find.byType(ActiveSessionScreen), findsOneWidget);
      expect(find.text('ADD A LIFT'), findsOneWidget);

      // And backing out leaves Track offering it back.
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('RESUME SESSION'), findsOneWidget);
    });
  });
}
