import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/stats/presentation/exercise_stats_screen.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_lift/src/features/tracking/presentation/lift_drawing.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'session_driver.dart';

/// What is drawn between the sheet and the dials: the bar as it has to be
/// loaded, how the lift is done, or nothing.
void main() {
  const barbell = 'Barbell Bench Press';
  const dumbbell = 'Incline Dumbbell Press';

  Future<void> pump(
    WidgetTester tester,
    List<(String, double)> lifts, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final start = DateTime(2027, 1, 14, 18, 30);
    final open = Session(
      id: 'open',
      name: 'Push',
      startedAt: start,
      exercises: <SessionExercise>[
        for (final (i, (name, kg)) in lifts.indexed)
          SessionExercise(
            id: 'e$i',
            name: name,
            orderIndex: i,
            sets: <SessionSet>[
              for (var n = 0; n < 2; n++)
                SessionSet(
                  id: 'e$i-$n',
                  setNumber: n + 1,
                  reps: 8,
                  weightKg: kg,
                ),
            ],
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ActiveSessionScreen(
          recorder: InMemorySessionRecorder(open),
          session: open,
          now: start.add(const Duration(minutes: 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final frames = find.descendant(
    of: find.byType(LiftDrawing),
    matching: find.byType(Image),
  );
  List<double> plates(WidgetTester tester) =>
      tester.widget<LoadedBar>(find.byType(LoadedBar)).load.side;

  testWidgets('a barbell lift draws the bar for the weight on the dial', (
    tester,
  ) async {
    await pump(tester, <(String, double)>[(barbell, 60)]);
    expect(plates(tester), <double>[20]);
    expect(frames, findsNothing);

    await tester.tap(find.byTooltip('More weight'));
    await tester.pumpAndSettle();
    expect(plates(tester), <double>[20, 1.25]);
  });

  testWidgets('it is the next bar while resting', (tester) async {
    await pump(tester, <(String, double)>[(barbell, 60)]);
    await logSet(tester);
    expect(heading('Rest'), findsOneWidget);
    expect(plates(tester), <double>[20]);
  });

  testWidgets('any other lift draws how it is done', (tester) async {
    await pump(tester, <(String, double)>[(dumbbell, 22)]);
    expect(find.byType(LoadedBar), findsNothing);
    expect(frames, findsNWidgets(2));
  });

  testWidgets('a weight under the bar, or a lift typed in, draws nothing', (
    tester,
  ) async {
    await pump(tester, <(String, double)>[
      (barbell, 15),
      ('Smith incline, feet up', 40),
    ]);
    expect(find.byType(LiftDrawing), findsNothing);
    await take(tester, 'Smith incline, feet up', 'set 1');
    expect(find.byType(LiftDrawing), findsNothing);
  });

  testWidgets('pressed, it opens what the lift has done', (tester) async {
    await pump(tester, <(String, double)>[(barbell, 60)]);
    await tester.tap(find.byType(LoadedBar));
    await tester.pumpAndSettle();
    expect(find.byType(ExerciseStatsScreen), findsOneWidget);
  });

  testWidgets('it gives way to the keyboard', (tester) async {
    await pump(tester, <(String, double)>[(barbell, 60)]);
    expect(find.byType(LoadedBar), findsOneWidget);
    await tester.showKeyboard(weightField);
    tester.view.viewInsets = const FakeViewPadding(bottom: 291 * 3);
    await tester.pumpAndSettle();
    expect(find.byType(LoadedBar), findsNothing);
    expect(weightField, findsOneWidget);
  });

  testWidgets('and to the sheet and the dials on a short phone', (
    tester,
  ) async {
    await pump(tester, <(String, double)>[
      (barbell, 60),
      (dumbbell, 22),
      ('Cable Fly', 15),
    ], size: const Size(320, 568));
    expect(find.byType(LoadedBar), findsNothing);
    expect(slab('Log set'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in <double>[1, 1.3, 2]) {
    for (final width in <double>[320, 360, 390]) {
      testWidgets('it fits ${width.round()} wide at $scale times the text', (
        tester,
      ) async {
        // Many plates, whose line under the bar is the longest there is.
        await pump(
          tester,
          <(String, double)>[(barbell, 157.5), (dumbbell, 22)],
          size: Size(width, 900),
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(LoadedBar), findsOneWidget);
        await take(tester, dumbbell, 'set 1');
        expect(tester.takeException(), isNull);
        expect(frames, findsNWidgets(2));
      });
    }
  }
}
