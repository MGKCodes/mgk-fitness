import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/core/database/app_database.dart' show AppDatabase;
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/tracking/data/drift_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'session_driver.dart';

const _bench = 'Barbell Bench Press';
const _incline = 'Incline Dumbbell Press';

/// One sheet and one set (decision 0012): which set is in hand, what the
/// button and the dials do to it, and that it all fits.
void main() {
  late AppDatabase db;
  late DriftSessionRecorder recorder;
  var counter = 0;
  final now = DateTime(2027, 1, 14, 18, 30);

  setUp(() {
    counter = 0;
    db = AppDatabase.memory();
    recorder = DriftSessionRecorder(db, idFactory: () => 'id-${++counter}');
  });

  tearDown(() async => db.close());

  Future<void> seed(
    List<(String, int)> lifts, {
    double kg = 60,
    int reps = 8,
  }) async {
    await recorder.start(name: 'Push', at: now);
    for (final (name, sets) in lifts) {
      final id = (await recorder.addExercise(name)).exercises.last.id;
      for (var i = 0; i < sets; i++) {
        await recorder.addSet(id, reps: reps, weightKg: kg);
      }
    }
  }

  /// A finished session of one lift, [daysAgo] days before.
  Session did(int daysAgo, String lift, List<(double, int)> sets) => Session(
    id: 'old-$daysAgo',
    name: 'Push',
    startedAt: now.subtract(Duration(days: daysAgo)),
    endedAt: now.subtract(Duration(days: daysAgo, hours: -1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'oe-$daysAgo',
        name: lift,
        orderIndex: 0,
        sets: <SessionSet>[
          for (final (i, (kg, reps)) in sets.indexed)
            SessionSet(
              id: 'os-$daysAgo-$i',
              setNumber: i + 1,
              weightKg: kg,
              reps: reps,
              isCompleted: true,
            ),
        ],
      ),
    ],
  );

  Future<void> pump(
    WidgetTester tester, {
    MassUnit unit = MassUnit.kilograms,
    List<Session> log = const <Session>[],
    Size size = const Size(390, 844),
    double scale = 1,
    double keyboard = 0,
    bool editing = false,
    VoidCallback? onOpenCoach,
  }) async {
    tester.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final session = (await recorder.current())!;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            viewInsets: EdgeInsets.only(bottom: keyboard),
          ),
          child: child!,
        ),
        home: ActiveSessionScreen(
          recorder: recorder,
          session: session,
          massUnit: unit,
          log: log,
          now: now.add(const Duration(minutes: 12, seconds: 40)),
          editing: editing,
          onOpenCoach: onOpenCoach,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<SessionSet>> stored([int lift = 0]) async =>
      (await recorder.current())!.exercises[lift].sets;

  List<SquareState> states(WidgetTester tester, [int lift = 0]) =>
      <SquareState>[for (final s in sheetLines(tester)[lift].squares) s.state];

  group('which set is in hand', () {
    testWidgets('it opens on the first set not logged', (tester) async {
      await seed(<(String, int)>[(_bench, 3), (_incline, 3)]);
      await recorder.updateSet((await stored()).first.id, isCompleted: true);
      await pump(tester);

      expect(heading('$_bench, set 2 of 3'), findsOneWidget);
      expect(states(tester), <SquareState>[
        SquareState.done,
        SquareState.now,
        SquareState.planned,
      ]);
      expect(sheetLines(tester).map((l) => l.strong), <bool>[true, false]);
    });

    testWidgets('pressing any square takes that set in hand, logged or not', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 3), (_incline, 3)]);
      final first = (await stored()).first.id;
      await recorder.updateSet(first, reps: 7, isCompleted: true);
      await pump(tester);

      await take(tester, _incline, 'set 3');
      expect(heading('$_incline, set 3 of 3'), findsOneWidget);
      expect(slab('Log set'), findsOneWidget);

      await take(tester, _bench, 'set 1');
      expect(heading('$_bench, set 1 of 3, logged'), findsOneWidget);
      expect(find.widgetWithText(TextField, '7'), findsOneWidget);
      expect(slab('Undo set'), findsOneWidget);
    });

    testWidgets("pressing a lift's name takes its next set, or its last", (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 2), (_incline, 2)]);
      for (final s in await stored()) {
        await recorder.updateSet(s.id, isCompleted: true);
      }
      await recorder.updateSet((await stored(1)).first.id, isCompleted: true);
      await pump(tester);

      await tester.tap(liftName(_bench));
      await tester.pumpAndSettle();
      expect(heading('$_bench, set 2 of 2, logged'), findsOneWidget);

      await tester.tap(liftName(_incline));
      await tester.pumpAndSettle();
      expect(heading('$_incline, set 2 of 2'), findsOneWidget);
    });
  });

  group('the button', () {
    testWidgets('logs the set and goes on, to the end of the session', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 2), (_incline, 1)]);
      await pump(tester);

      await logSet(tester);
      expect((await stored()).map((s) => s.isCompleted), <bool>[true, false]);
      expect(find.text('Next: set 2, 60 kg for 8.'), findsOneWidget);
      await tester.tap(slab('Start set 2'));
      await tester.pumpAndSettle();
      expect(heading('$_bench, set 2 of 2'), findsOneWidget);

      await logSet(tester);
      expect(find.text('Next: $_incline, set 1, 60 kg for 8.'), findsOneWidget);
      await tester.tap(slab('Start set 1'));
      await tester.pumpAndSettle();
      expect(heading('$_incline, set 1 of 1'), findsOneWidget);

      await logSet(tester);
      expect((await recorder.current())!.completedSets, 3);
      // Nothing left, so the last one stays in hand.
      expect(find.text('That was the last set.'), findsOneWidget);
      await tester.tap(slab('Done'));
      await tester.pumpAndSettle();
      expect(slab('Undo set'), findsOneWidget);
    });

    testWidgets('a set passed over is come back to before the next lift', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 3), (_incline, 1)]);
      await pump(tester);
      await take(tester, _bench, 'set 3');
      await logSet(tester);
      expect(states(tester).first, SquareState.now);
    });

    testWidgets('a double press logs one set', (tester) async {
      await seed(<(String, int)>[(_bench, 3)]);
      await pump(tester);

      final button = tester.getCenter(slab('Log set'));
      await tester.tapAt(button);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(button);
      await tester.pumpAndSettle();

      expect((await recorder.current())!.completedSets, 1);
      expect(heading('Rest'), findsOneWidget, reason: 'nor is it skipped');
    });

    testWidgets('undoes a logged set, which stays in hand', (tester) async {
      await seed(<(String, int)>[(_bench, 2)]);
      await recorder.updateSet((await stored()).first.id, isCompleted: true);
      await pump(tester);

      await take(tester, _bench, 'set 1');
      await tester.tap(slab('Undo set'));
      await tester.pumpAndSettle();

      expect((await stored()).first.isCompleted, isFalse);
      expect(heading('$_bench, set 1 of 2'), findsOneWidget);
      expect(slab('Log set'), findsOneWidget);
    });
  });

  group('the dials', () {
    testWidgets('plus and minus write what typing the figure writes', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 1)]);
      await pump(tester);

      await tester.tap(find.byTooltip('More weight'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '62.5'), findsOneWidget);
      expect((await stored()).single.weightKg, 62.5);
      await tester.tap(find.byTooltip('Less weight'));
      await tester.tap(find.byTooltip('Less weight'));
      await tester.pumpAndSettle();
      expect((await stored()).single.weightKg, 57.5);

      await tester.tap(find.byTooltip('More reps'));
      await tester.pumpAndSettle();
      expect((await stored()).single.reps, 9);
      await tester.tap(find.byTooltip('Fewer reps'));
      await tester.tap(find.byTooltip('Fewer reps'));
      await tester.pumpAndSettle();
      expect((await stored()).single.reps, 7);
    });

    testWidgets('in pounds, a step lands on the weight typing it would', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 1)], kg: Mass.pounds(135).kilograms);
      await pump(tester, unit: MassUnit.pounds);

      await tester.tap(find.byTooltip('More weight'));
      await tester.pumpAndSettle();
      final stepped = (await stored()).single.weightKg;
      expect(find.widgetWithText(TextField, '140'), findsOneWidget);

      await tester.enterText(weightField, '135');
      await leaveField(tester);
      await tester.enterText(weightField, '140');
      await leaveField(tester);
      expect((await stored()).single.weightKg, stepped);
    });

    testWidgets('the step is what the lift is loaded with', (tester) async {
      await seed(<(String, int)>[(_incline, 1)], kg: 22);
      await pump(tester);
      await tester.tap(find.byTooltip('More weight'));
      await tester.pumpAndSettle();
      expect((await stored()).single.weightKg, 24);
    });

    testWidgets('neither goes below nothing, nor past its limit', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 1)], kg: 999, reps: 200);
      await pump(tester);
      await tester.tap(find.byTooltip('More weight'));
      await tester.pumpAndSettle();
      expect(find.text('Weights stop at 1000 kg.'), findsOneWidget);
      expect((await stored()).single.weightKg, 999);
      await tester.tap(find.byTooltip('More reps'));
      await tester.pumpAndSettle();
      expect((await stored()).single.reps, 200);
      // The message goes before what is under it is pressed.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      await tester.enterText(weightField, '1');
      await leaveField(tester);
      await tester.enterText(repsField, '0');
      await leaveField(tester);
      await tester.tap(find.byTooltip('Less weight'));
      await tester.tap(find.byTooltip('Fewer reps'));
      await tester.pumpAndSettle();
      expect((await stored()).single.weightKg, 0);
      expect((await stored()).single.reps, 0);
    });

    testWidgets('a number being typed goes to its own set when a square is '
        'pressed', (tester) async {
      await seed(<(String, int)>[(_bench, 2)]);
      await pump(tester);
      await tester.enterText(weightField, '70');
      await tester.pump();
      await take(tester, _bench, 'set 2');

      expect((await stored()).map((s) => s.weightKg), <double>[70, 60]);
      expect(find.widgetWithText(TextField, '60'), findsOneWidget);
    });
  });

  group('a square is solid only when it beat last time', () {
    testWidgets('set by set: heavier, or as heavy for more reps', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 5)]);
      const today = <(double, int)>[
        (62.5, 3), // heavier than 60
        (60, 9), // as heavy, one more
        (60, 8), // the same
        (57.5, 12), // lighter, whatever the reps
        (80, 8), // last time had no fifth set
      ];
      for (final (i, s) in (await stored()).indexed) {
        await recorder.updateSet(
          s.id,
          weightKg: today[i].$1,
          reps: today[i].$2,
          isCompleted: true,
        );
      }
      await recorder.addExercise(_incline);
      await pump(
        tester,
        log: <Session>[
          did(7, _bench, <(double, int)>[(60, 8), (60, 8), (60, 8), (60, 8)]),
        ],
      );
      await tester.tap(liftName(_incline));
      await tester.pumpAndSettle();

      expect(states(tester), <SquareState>[
        SquareState.beat,
        SquareState.beat,
        SquareState.done,
        SquareState.done,
        SquareState.done,
      ]);
    });

    testWidgets('with no last time, it is only done', (tester) async {
      await seed(<(String, int)>[(_bench, 2)]);
      await recorder.updateSet((await stored()).first.id, isCompleted: true);
      await pump(tester);
      expect(states(tester).first, SquareState.done);
    });

    testWidgets('correcting an old session, last time is the one before it', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 2)]);
      await recorder.updateSet((await stored()).first.id, isCompleted: true);
      await pump(
        tester,
        editing: true,
        log: <Session>[
          did(7, _bench, <(double, int)>[(57.5, 8)]),
          did(-7, _bench, <(double, int)>[(70, 8)]),
        ],
      );
      expect(states(tester).first, SquareState.beat);
      expect(find.textContaining('57.5 kg for 8'), findsOneWidget);
    });
  });

  group('correcting a past session', () {
    testWidgets('the same sheet and dials, with no clock and no rest', (
      tester,
    ) async {
      await seed(<(String, int)>[(_bench, 2)]);
      await recorder.updateSet((await stored()).first.id, isCompleted: true);
      await pump(tester, editing: true);

      expect(find.text('Editing, Thu 14 Jan'), findsOneWidget);
      expect(find.text('12:40'), findsNothing);
      expect(headerButton('Done'), findsOneWidget);
      expect(find.text('Finish'), findsNothing);
      expect(find.textContaining('REST'), findsNothing);

      await take(tester, _bench, 'set 1');
      await tester.tap(find.byTooltip('More reps'));
      await tester.pumpAndSettle();
      expect((await stored()).first.reps, 9);
      await take(tester, _bench, 'set 2');
      await logSet(tester);
      expect((await recorder.current())!.completedSets, 2);
      expect(find.textContaining('REST'), findsNothing);
    });
  });

  testWidgets("the coach's mark opens the coach, and is not there without "
      'one', (tester) async {
    await seed(<(String, int)>[(_bench, 1)]);
    var opened = 0;
    await pump(tester, onOpenCoach: () => opened++);
    await tester.tap(find.byTooltip('Ask the coach'));
    expect(opened, 1);

    await pump(tester);
    expect(find.byType(CoachBadge), findsNothing);
  });

  group('it fits', () {
    const names = <String>[
      _bench,
      _incline,
      'Single-Arm Cable Lateral Raise (Behind The Back)',
      'Cable Fly',
      'Barbell Back Squat',
      'Barbell Row',
      'Lat Pulldown',
      'Leg Press',
      'Cable Tricep Pushdown',
      'Dumbbell Shoulder Press',
      'Face Pull',
      'Dips',
    ];

    for (final (Size size, double scale) in const <(Size, double)>[
      (Size(390, 844), 1),
      (Size(320, 568), 1),
      (Size(390, 844), 2),
      (Size(320, 568), 2),
    ]) {
      final where =
          '${size.width.round()} by ${size.height.round()}, text at $scale';

      testWidgets('$where: twelve lifts, the one in hand in view', (
        tester,
      ) async {
        await seed(<(String, int)>[for (final n in names) (n, 3)]);
        for (var lift = 0; lift < 10; lift++) {
          for (final s in await stored(lift)) {
            await recorder.updateSet(s.id, isCompleted: true);
          }
        }
        await pump(tester, size: size, scale: scale, onOpenCoach: () {});
        expect(tester.takeException(), isNull);
        expect(heading('Face Pull, set 1 of 3'), findsOneWidget);
        final sheet = tester.getRect(find.byType(SetSheet));
        final row = tester.getRect(liftName('Face Pull'));
        expect(row.top, greaterThanOrEqualTo(sheet.top));
        expect(row.bottom, lessThanOrEqualTo(sheet.bottom + 1));

        await logSet(tester);
        expect(tester.takeException(), isNull);
        expect(heading('Rest'), findsOneWidget);
        for (final part in <Finder>[
          find.text('1:30'),
          slab('+30 s'),
          slab('Start set 2'),
        ]) {
          expect(tester.getRect(part).bottom, lessThanOrEqualTo(size.height));
          expect(tester.getRect(part).top, greaterThanOrEqualTo(sheet.top));
        }
      });

      testWidgets('$where: six sets on a lift, and the keyboard up', (
        tester,
      ) async {
        await seed(<(String, int)>[(_bench, 6), (_incline, 3)]);
        await pump(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        await take(tester, _bench, 'set 6');
        expect(tester.takeException(), isNull);

        await pump(tester, size: size, scale: scale, keyboard: 260);
        await tester.showKeyboard(weightField);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Next field'), findsOneWidget);
        expect(
          tester.getRect(weightField).bottom,
          lessThanOrEqualTo(size.height - 260),
        );
      });

      testWidgets('$where: the menus', (tester) async {
        await seed(<(String, int)>[(names[2], 3)]);
        await pump(tester, size: size, scale: scale);
        await liftMenu(tester);
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await sessionMenu(tester);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('an empty session, small and large', (tester) async {
      await recorder.start(name: 'Push', at: now);
      await pump(tester, size: const Size(320, 568), scale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
