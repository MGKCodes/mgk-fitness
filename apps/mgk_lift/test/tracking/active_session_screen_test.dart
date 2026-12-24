import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/workout_library.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_units/mgk_units.dart';

import 'session_driver.dart';

void main() {
  navigationTests();
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  var counter = 0;

  setUp(() {
    counter = 0;
    db = AppDatabase.memory();
    recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++counter}');
  });

  tearDown(() async => db.close());

  Future<Widget> screen({
    MassUnit unit = MassUnit.kilograms,
    WorkoutLibrary? withLibrary,
    DateTime? now,
  }) async {
    final session = await recorder.current() ?? await recorder.start();
    return MaterialApp(
      home: ActiveSessionScreen(
        recorder: recorder,
        session: session,
        massUnit: unit,
        library: withLibrary,
        now: now,
      ),
    );
  }

  testWidgets('a weight typed in pounds is stored in kilograms', (
    WidgetTester tester,
  ) async {
    // The whole point of the units work. What the lifter types is theirs; what
    // reaches the database is always metric.
    await recorder.start();
    await recorder.addExercise('Bench press');
    await recorder.addSet('id-2');

    await tester.pumpWidget(await screen(unit: MassUnit.pounds));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '225');
    // Saved on the way out of the field, not per keystroke.
    await leaveField(tester);

    final stored = await db.select(db.exerciseSets).getSingle();
    expect(stored.weightKg, closeTo(102.058, 0.001));
  });

  testWidgets('a stored kilogram weight renders as a loadable pound value', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Squat');
    await recorder.addSet('id-2');
    // 225 lb exactly, stored canonically.
    await recorder.updateSet('id-3', weightKg: 102.058283, reps: 5);

    await tester.pumpWidget(await screen(unit: MassUnit.pounds));
    await tester.pumpAndSettle();

    // Not 220.5 — plates are discrete and the conversion is not.
    expect(find.widgetWithText(TextField, '225'), findsOneWidget);
  });

  testWidgets('the same weight renders in kilograms when that is the choice', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Squat');
    await recorder.addSet('id-2');
    await recorder.updateSet('id-3', weightKg: 100, reps: 5);

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, '100'), findsOneWidget);
  });

  testWidgets('finish is unavailable until a set is actually completed', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Row');
    await recorder.addSet('id-2');

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    // A set exists but nothing was logged. Finishing would write an empty
    // session to the log and an empty card to the cross-app feed.
    //
    // Finish lives in the header rather than as a full-width slab at the
    // bottom: that slab read as the screen's purpose, when it is the thing you
    // press once, at the end.
    TextButton finish() =>
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Finish'));
    expect(finish().onPressed, isNull);

    await tester.enterText(repsField, '5');
    await leaveField(tester);
    await logSet(tester);
    expect(finish().onPressed, isNotNull);
  });

  testWidgets('an empty set says which number is which', (
    WidgetTester tester,
  ) async {
    // Found on device: Flutter renders suffixText only once a field has
    // content, so a fresh row was two identical boxes with nothing to say which
    // was weight and which was reps. Each dial says its own name.
    await recorder.start();
    await recorder.addExercise('Press');
    await recorder.addSet('id-2');

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    expect(find.text('WEIGHT'), findsOneWidget);
    // Beside the figure, and over the sheet's last column.
    expect(find.text('kg'), findsOneWidget);
    expect(find.text('KG'), findsOneWidget);
    expect(find.text('REPS'), findsOneWidget);
  });

  testWidgets('the unit on the screen follows the chosen one', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Press');
    await recorder.addSet('id-2');

    await tester.pumpWidget(await screen(unit: MassUnit.pounds));
    await tester.pumpAndSettle();

    expect(find.text('LB'), findsOneWidget);
    expect(find.text('lb'), findsOneWidget);
    expect(find.text('KG'), findsNothing);
    expect(find.text('kg'), findsNothing);
  });

  testWidgets('a catalogue movement carries its muscle group and loading', (
    WidgetTester tester,
  ) async {
    // A bare name tells a lifter nothing they did not already know. The sheet
    // has no room to say it, so the lift's menu does.
    await recorder.start();
    await recorder.addExercise('Barbell Bench Press');

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    expect(liftName('Barbell Bench Press'), findsOneWidget);
    await liftMenu(tester);
    expect(find.text('Chest, barbell'), findsOneWidget);
  });

  testWidgets('a movement they typed is a first-class case, not an error', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Smith machine incline press, feet up');

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    await liftMenu(tester);
    expect(find.text('Your own movement'), findsOneWidget);
  });

  testWidgets('an empty session offers the library before a blank card', (
    WidgetTester tester,
  ) async {
    // The first session is otherwise the hardest: a blank list asks someone to
    // remember what a push day is before they can log anything.
    //
    // **What the second action opens changed and the reason for having one did
    // not.** It used to be `Use a template`, straight into the fifteen
    // app-provided premades — the thing "Lift templates are the coach's
    // grounding layer, not a user-facing library" rules out. It is now the
    // lifter's own saved workouts, with the premades one step further in as
    // something you add to that list. See workout_library_surface_test.dart.
    await recorder.start();

    await tester.pumpWidget(
      await screen(withLibrary: InMemoryWorkoutLibrary()),
    );
    await tester.pumpAndSettle();

    expect(slab('Your workouts'), findsOneWidget);
    expect(find.textContaining('template'), findsNothing);
    expect(slab('Add exercise'), findsOneWidget);
  });

  testWidgets('a saved workout lays out its sets, and no weight of its own', (
    WidgetTester tester,
  ) async {
    // A saved workout says what to do — three sets of eight — and never what
    // to lift (decision D4). With no history there is no weight to carry, so
    // the rows open blank, and nothing is ticked on the lifter's behalf.
    await recorder.start();
    await recorder.fillFromLibrary(
      workoutId: 'saved-1',
      name: 'Push',
      movements: seedWorkout(
        const <TemplateMovement>[
          TemplateMovement('Barbell Bench Press', repTarget: 8),
          TemplateMovement('Dumbbell Shoulder Press', sets: 2),
        ],
        const <Session>[],
        now: DateTime(2026, 8, 12, 18),
      ),
    );

    final session = await recorder.current();
    expect(session!.exercises, hasLength(2));
    expect(session.exercises.map((e) => e.sets.length), <int>[3, 2]);
    expect(session.exercises.first.sets.map((s) => s.reps), <int>[8, 8, 8]);
    expect(session.completedSets, 0);
    expect(session.volumeKg, 0);
  });

  testWidgets('an empty session can still be discarded', (
    WidgetTester tester,
  ) async {
    // Found on device. With nothing logged, Finish is disabled and backing out
    // leaves the session open — so Track would offer to resume a session that
    // never happened, with no way to get rid of it.
    await recorder.start();

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();

    expect(find.text('Discard session'), findsOneWidget);
  });

  group('rest between sets', () {
    /// A session with one exercise and one untouched set, ready to log.
    Future<void> oneOpenSet() async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet('id-3', reps: 6, weightKg: 85);
      await recorder.addSet('id-2');
    }

    testWidgets('no rest is running until a set is logged', (
      WidgetTester tester,
    ) async {
      await oneOpenSet();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      expect(heading('Rest'), findsNothing);
    });

    testWidgets('logging a set starts it', (WidgetTester tester) async {
      await oneOpenSet();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await logSet(tester);

      expect(heading('Rest'), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget);
    });

    testWidgets('undoing a set does not start it', (WidgetTester tester) async {
      // Undoing is a correction to the log, not the end of a set. Starting a
      // countdown for it would be the app misreading what happened.
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 6,
        weightKg: 85,
        isCompleted: true,
      );
      await recorder.addSet('id-2');

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await take(tester, 'Barbell Bench Press', 'set 1');
      await tester.tap(slab('Undo set'));
      await tester.pumpAndSettle();
      expect((await recorder.current())!.completedSets, 0);

      expect(heading('Rest'), findsNothing);
    });

    testWidgets('it can be skipped, by starting the next set', (
      WidgetTester tester,
    ) async {
      await oneOpenSet();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await logSet(tester);
      await tester.tap(slab('Start set 2'));
      await tester.pumpAndSettle();

      expect(heading('Rest'), findsNothing);
    });

    testWidgets('adding time extends it', (WidgetTester tester) async {
      await oneOpenSet();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await logSet(tester);
      await tester.tap(slab('+30 s'));
      await tester.pump();

      expect(find.text('2:00'), findsOneWidget);
    });

    testWidgets('the adjusted length carries to the next set', (
      WidgetTester tester,
    ) async {
      // Someone adding thirty seconds between every set means it. Asking again
      // each time is the app refusing to learn something it has been told.
      await oneOpenSet();
      // Pinned: the length is what is asked here, not a second gone by.
      await tester.pumpWidget(await screen(now: DateTime.now()));
      await tester.pumpAndSettle();

      await logSet(tester);
      await tester.tap(slab('+30 s'));
      await tester.pump();

      // Log the second set: the new rest starts at the remembered length.
      await tester.tap(slab('Start set 2'));
      await tester.pumpAndSettle();
      expect(slab('Rest 2:00'), findsOneWidget);
      await logSet(tester);

      expect(find.text('2:00'), findsOneWidget);
    });

    testWidgets('the log stays reachable while resting', (
      WidgetTester tester,
    ) async {
      // A part of the screen, not a dialog. Resting is exactly when someone
      // notices they typed 8 instead of 6, and a modal would be in the way.
      await oneOpenSet();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await logSet(tester);

      expect(heading('Rest'), findsOneWidget);
      await take(tester, 'Barbell Bench Press', 'set 1');
      await tester.enterText(weightField, '90');
      await leaveField(tester);

      final stored = await (db.select(
        db.exerciseSets,
      )..where((s) => s.id.equals('id-3'))).getSingle();
      expect(stored.weightKg, 90);
    });
  });

  group('warm-ups', () {
    testWidgets('a warm-up is marked, not left looking like a working set', (
      WidgetTester tester,
    ) async {
      // Found by screenshotting a session: the warm-up was ticked like every
      // other set but counted toward neither the volume nor the set count, so
      // the list showed four ticks above a header reading three with nothing
      // saying which one had been discounted.
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 10,
        weightKg: 60,
        isCompleted: true,
        setType: SetType.warmup,
      );
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-4',
        reps: 6,
        weightKg: 85,
        isCompleted: true,
      );
      await recorder.addSet('id-2');

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      // Its square reads W rather than its reps, and the set after it is the
      // first.
      expect(find.text('W'), findsOneWidget);
      expect(square('Barbell Bench Press', 'warm-up'), findsOneWidget);
      expect(square('Barbell Bench Press', 'set 1'), findsOneWidget);
      // Only the working set counts, and the session's menu says so.
      await sessionMenu(tester);
      expect(find.text('1 set logged, 1 lift, 510 kg lifted'), findsOneWidget);
    });

    testWidgets('a set is made a warm-up from the menu, two presses away', (
      WidgetTester tester,
    ) async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 10,
        weightKg: 60,
        isCompleted: true,
      );
      await recorder.addSet('id-2');

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();
      await take(tester, 'Barbell Bench Press', 'set 1');
      await liftMenu(tester, 'Warm-up');

      // It still happened, it just stops counting.
      expect(find.text('W'), findsOneWidget);
      final stored = await (db.select(
        db.exerciseSets,
      )..where((s) => s.id.equals('id-3'))).getSingle();
      expect(stored.setType, 'warmup');
      expect(stored.isCompleted, isTrue);
      expect((await recorder.current())!.volumeKg, 0);
    });

    testWidgets(
      'a set can be any of the four, and only a warm-up does not count',
      (WidgetTester tester) async {
        // This was the marker's cycle, one tap after another. The menu names all
        // four, so the kind wanted is one press and not up to three.
        await recorder.start();
        await recorder.addExercise('Barbell Bench Press');
        await recorder.addSet('id-2');
        await recorder.updateSet(
          'id-3',
          reps: 10,
          weightKg: 60,
          isCompleted: true,
          setType: SetType.warmup,
        );

        await tester.pumpWidget(await screen());
        await tester.pumpAndSettle();
        Future<double> volume() async => (await recorder.current())!.volumeKg;

        expect(find.text('W'), findsOneWidget);
        expect(await volume(), 0);

        await liftMenu(tester, 'Drop set');
        expect(find.text('D10'), findsOneWidget);
        // A drop set is training that happened at a real load, so it counts.
        expect(await volume(), 600);

        await liftMenu(tester, 'To failure');
        expect(find.text('F10'), findsOneWidget);
        expect(await volume(), 600);

        await liftMenu(tester, 'Working');
        expect(square('Barbell Bench Press', 'set 1'), findsOneWidget);
        expect(await volume(), 600);
      },
    );

    testWidgets('a drop set and a failure set survive a round trip', (
      WidgetTester tester,
    ) async {
      // The reason this matters is not the UI. `SetType.fromStored` mapped
      // every unrecognised value to `working`, so the `dropset` and `failure`
      // rows the shipped app already wrote to the cloud were being read back
      // as ordinary working sets. This pins the mapping in both directions.
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet('id-3', setType: SetType.dropSet);

      final stored = await (db.select(
        db.exerciseSets,
      )..where((s) => s.id.equals('id-3'))).getSingle();
      expect(stored.setType, 'dropset');

      expect(SetType.fromStored('dropset'), SetType.dropSet);
      expect(SetType.fromStored('failure'), SetType.failure);
      expect(SetType.fromStored('warmup'), SetType.warmup);
      expect(SetType.fromStored(null), SetType.working);
      // Anything a future client invents reads as working rather than
      // vanishing from the lifter's totals.
      expect(SetType.fromStored('superset'), SetType.working);

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();
      expect(find.text('D'), findsOneWidget);
    });
  });

  group('removing a set', () {
    testWidgets('the menu removes the set in hand, and only it', (
      WidgetTester tester,
    ) async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 10,
        weightKg: 60,
        isCompleted: true,
      );
      await recorder.addSet('id-2');

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();
      expect(sheetLines(tester).single.squares, hasLength(2));

      await take(tester, 'Barbell Bench Press', 'set 1');
      await liftMenu(tester, 'Remove set 1');

      expect(sheetLines(tester).single.squares, hasLength(1));
      final left = await db.select(db.exerciseSets).get();
      expect(left.length, 1);
      expect(left.single.id, isNot('id-3'));
    });
  });

  group('a finished movement', () {
    // It used to fold to one line, because every open card was 350 pixels. On
    // the sheet a lift is a row whether it is done or not.

    Future<void> oneLogged() async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 6,
        weightKg: 85,
        isCompleted: true,
      );
    }

    testWidgets('says what was done, in its row', (WidgetTester tester) async {
      await oneLogged();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      final line = sheetLines(tester).single;
      expect(line.end, '85');
      expect(line.squares.single.text, '6');
      expect(
        line.semanticsLabel,
        'Barbell Bench Press, 1 of 1 sets logged, 85 kg',
      );
    });

    testWidgets('takes another set, which is then the one in hand', (
      WidgetTester tester,
    ) async {
      // "Finished" is the app's guess. The lifter may want another set, and
      // must not have to delete and add the movement again to get one.
      await oneLogged();
      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      await liftMenu(tester, 'Add a set');
      expect(heading('Barbell Bench Press, set 2 of 2'), findsOneWidget);

      await logSet(tester);
      expect((await recorder.current())!.completedSets, 2);
    });

    testWidgets('its weight is a working set, not a warm-up', (
      WidgetTester tester,
    ) async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-3',
        reps: 10,
        weightKg: 100,
        isCompleted: true,
        setType: SetType.warmup,
      );
      await recorder.addSet('id-2');
      await recorder.updateSet(
        'id-4',
        reps: 6,
        weightKg: 85,
        isCompleted: true,
        setType: SetType.working,
      );

      await tester.pumpWidget(await screen());
      await tester.pumpAndSettle();

      expect(sheetLines(tester).single.end, '85');
    });
  });

  group('a new best, as it happens (#3)', () {
    /// Last week's bench, with 90 × 5 at the top.
    final lastWeek = Session(
      id: 'old',
      name: 'Push',
      startedAt: DateTime(2026, 10, 5, 18),
      endedAt: DateTime(2026, 10, 5, 19),
      exercises: const <SessionExercise>[
        SessionExercise(
          id: 'oe',
          name: 'Barbell Bench Press',
          orderIndex: 0,
          sets: <SessionSet>[
            SessionSet(
              id: 'os',
              setNumber: 1,
              weightKg: 90,
              reps: 5,
              isCompleted: true,
            ),
          ],
        ),
      ],
    );

    /// Opens a bench with one set of [kg] × [reps] and logs it.
    Future<void> tick(WidgetTester tester, double kg, int reps) async {
      await recorder.start();
      await recorder.addExercise('Barbell Bench Press');
      await recorder.addSet('id-2');
      await recorder.updateSet('id-3', reps: reps, weightKg: kg);
      await recorder.addSet('id-2');
      final session = (await recorder.current())!;
      await tester.pumpWidget(
        MaterialApp(
          home: ActiveSessionScreen(
            recorder: recorder,
            session: session,
            log: <Session>[lastWeek],
            onOpenCoach: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await logSet(tester);
    }

    testWidgets('heavier than ever says so', (WidgetTester tester) async {
      await tick(tester, 92.5, 3);
      expect(find.text('New best: Barbell Bench Press'), findsOneWidget);
      expect(
        find.textContaining('92.5 kg × 3. Your heaviest yet, past 90 kg.'),
        findsOneWidget,
      );
    });

    testWidgets('as heavy for more reps says so', (WidgetTester tester) async {
      await tick(tester, 90, 6);
      expect(
        find.textContaining('Your most reps at that weight, up from 5.'),
        findsOneWidget,
      );
    });

    testWidgets('a bigger estimate at a lighter weight says nothing', (
      WidgetTester tester,
    ) async {
      // 85 × 10 estimates past 90 × 5, and 2.0.0 announced it. Nothing
      // heavier went on the bar.
      await tick(tester, 85, 10);
      expect(find.textContaining('New best'), findsNothing);
    });
  });

  testWidgets('volume is shown in the chosen unit', (
    WidgetTester tester,
  ) async {
    await recorder.start();
    await recorder.addExercise('Deadlift');
    await recorder.addSet('id-2');
    await recorder.updateSet('id-3', reps: 5, weightKg: 100, isCompleted: true);

    await tester.pumpWidget(await screen());
    await tester.pumpAndSettle();
    await sessionMenu(tester);
    expect(find.textContaining('500 kg'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.pumpWidget(await screen(unit: MassUnit.pounds));
    await tester.pumpAndSettle();
    await sessionMenu(tester);
    // 500 kg is 1102.31 lb, snapped to the pound.
    expect(find.textContaining('1102 lb'), findsOneWidget);
  });
}

/// Item 4's finding: the screen had no way out but Finish (disabled until a set
/// is logged) and Discard.
void navigationTests() {
  testWidgets('there is a way back that is not Finish or Discard', (
    WidgetTester tester,
  ) async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final recorder = DriftSessionRecorder(db);
    final session = await recorder.start(name: 'Push');

    await tester.pumpWidget(
      MaterialApp(
        home: ActiveSessionScreen(recorder: recorder, session: session),
      ),
    );
    await tester.pumpAndSettle();

    // Finish is disabled with nothing logged, which is correct and is exactly
    // why a back affordance has to exist independently of it.
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
  });
}
