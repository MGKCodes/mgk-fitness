import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/domain/template_movement.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'session_driver.dart';

/// A session says why each movement opened at the weight it did.
///
/// The app worked the weight out and then kept the reason to itself: the
/// fields held a number and nothing said where it came from. The same call
/// that fills the sets in now writes one line under what is in hand.
void main() {
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  var counter = 0;
  final now = DateTime(2026, 12, 21, 18);

  setUp(() {
    counter = 0;
    db = AppDatabase.memory();
    recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++counter}');
  });

  tearDown(() async => db.close());

  Session did(int daysAgo, String movement, List<(double, int)> sets) {
    final on = now.subtract(Duration(days: daysAgo));
    return Session(
      id: 'd$daysAgo-$movement',
      name: 'Push',
      startedAt: on,
      endedAt: on.add(const Duration(hours: 1)),
      exercises: <SessionExercise>[
        SessionExercise(
          id: 'e',
          name: movement,
          orderIndex: 0,
          sets: <SessionSet>[
            for (final (kg, reps) in sets)
              SessionSet(
                id: 's',
                setNumber: 1,
                reps: reps,
                weightKg: kg,
                isCompleted: true,
              ),
          ],
        ),
      ],
    );
  }

  Future<void> pump(
    WidgetTester tester,
    Session session, {
    List<Session> log = const <Session>[],
    Map<String, String> reasons = const <String, String>{},
    MassUnit unit = MassUnit.kilograms,
  }) async {
    tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ActiveSessionScreen(
          recorder: recorder,
          session: session,
          massUnit: unit,
          log: log,
          reasons: reasons,
          now: now,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A session from [workout], started the way Track starts one.
  Future<Session> startFrom(
    List<TemplateMovement> workout,
    List<Session> log,
  ) async {
    await recorder.start(name: 'Push', at: now);
    return recorder.fillFromLibrary(
      workoutId: 'saved-1',
      name: 'Push',
      movements: seedWorkout(workout, log, now: now),
      snapshot: TemplateMovement.encode(workout),
    );
  }

  testWidgets('from a saved workout: up, held, and nothing for a first time', (
    tester,
  ) async {
    final log = <Session>[
      did(3, 'Barbell Bench Press', <(double, int)>[(80, 8), (80, 8), (80, 8)]),
      did(3, 'Cable Fly', <(double, int)>[(20, 12), (20, 12), (20, 7)]),
    ];
    final session = await startFrom(const <TemplateMovement>[
      TemplateMovement('Barbell Bench Press', repTarget: 8),
      TemplateMovement('Cable Fly', repTarget: 12),
      TemplateMovement('Dips'),
    ], log);

    await pump(tester, session, log: log);

    expect(
      find.text('Up to 82.5 kg. You got all 3 sets of 8 at 80 kg.'),
      findsOneWidget,
    );
    expect(find.text('Last time, 18 Dec: 80 kg for 8, 8, 8.'), findsOneWidget);
    expect(find.textContaining('20 kg again'), findsNothing);
    await tester.tap(liftName('Cable Fly'));
    await tester.pumpAndSettle();
    expect(
      find.text('20 kg again. All 3 sets of 12 moves it up.'),
      findsOneWidget,
    );
    // And the fields hold what the line says.
    final bench = session.exercises.first;
    expect(bench.sets.map((s) => s.weightKg), <double>[82.5, 82.5, 82.5]);
    final fly = session.exercises[1];
    expect(fly.sets.map((s) => s.weightKg), <double>[20, 20, 20]);
    expect(fly.sets.map((s) => s.reps), <int>[12, 12, 12]);
    // Never done, and the workout names no reps: nothing to say.
    await tester.tap(liftName('Dips'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last time'), findsNothing);
    expect(find.textContaining('again'), findsNothing);
    expect(find.textContaining('comfortably'), findsNothing);
  });

  testWidgets('in pounds, the line is in pounds', (tester) async {
    final kg = Mass.pounds(135).kilograms;
    final log = <Session>[
      did(3, 'Barbell Bench Press', <(double, int)>[(kg, 5), (kg, 5), (kg, 5)]),
    ];
    await recorder.start(name: 'Push', at: now);
    const workout = <TemplateMovement>[
      TemplateMovement('Barbell Bench Press', repTarget: 5),
    ];
    final session = await recorder.fillFromLibrary(
      workoutId: 'saved-1',
      name: 'Push',
      movements: seedWorkout(
        workout,
        log,
        now: now,
        unit: MassUnit.pounds,
        equipmentOf: (_) => 'Barbell',
      ),
      snapshot: TemplateMovement.encode(workout),
    );

    await pump(tester, session, log: log, unit: MassUnit.pounds);

    expect(
      find.text('Up to 140 lb. You got all 3 sets of 5 at 135 lb.'),
      findsOneWidget,
    );
  });

  testWidgets('from a plan, the line is the one the plan worked out', (
    tester,
  ) async {
    await recorder.start(name: 'Upper', at: now);
    final session = await recorder.addExercise('Barbell Bench Press');

    await pump(
      tester,
      session,
      reasons: const <String, String>{
        'barbell bench press': '80 kg again. All 3 sets of 5 moves it up.',
      },
    );

    expect(
      find.text('80 kg again. All 3 sets of 5 moves it up.'),
      findsOneWidget,
    );
  });

  testWidgets('a movement added by hand says nothing', (tester) async {
    // It opens as last time. A line saying "up to 82.5 kg" over a field
    // holding 80 would be the app arguing with itself.
    final log = <Session>[
      did(3, 'Barbell Bench Press', <(double, int)>[(80, 8), (80, 8), (80, 8)]),
    ];
    await recorder.start(name: 'Push', at: now);
    final session = await recorder.addExercise('Barbell Bench Press');

    await pump(tester, session, log: log);

    expect(find.textContaining('Up to'), findsNothing);
    expect(find.textContaining('again.'), findsNothing);
  });
}
