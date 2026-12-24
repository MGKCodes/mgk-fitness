import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/data/in_memory_session_recorder.dart';
import 'package:mgk_lift/src/features/tracking/domain/rest_lengths.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/active_session_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'session_driver.dart';

/// The rest where the dials were, and in the header once they are back: it is
/// not a mode, and nothing on the sheet waits for it.
void main() {
  const lift = 'Barbell Bench Press';
  final start = DateTime(2027, 1, 14, 18, 30);

  Session session() => Session(
    id: 'open',
    name: 'Push',
    startedAt: start,
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e',
        name: lift,
        orderIndex: 0,
        sets: <SessionSet>[
          for (var i = 0; i < 3; i++)
            SessionSet(id: 's$i', setNumber: i + 1, reps: 8, weightKg: 62.5),
        ],
      ),
    ],
  );

  /// [now] pins the clock, and is moved by pumping the screen again.
  Future<void> pump(
    WidgetTester tester, {
    Duration after = const Duration(minutes: 5),
    bool resting = false,
    Duration rested = Duration.zero,
    RestLengths? lengths,
  }) async {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final open = session();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ActiveSessionScreen(
          key: ValueKey<String>('$resting $rested'),
          recorder: _recorder ??= InMemorySessionRecorder(open),
          session: open,
          now: start.add(after),
          startRestOnOpen: resting,
          restElapsedOnOpen: rested,
          restLengths: lengths,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => _recorder = null);

  testWidgets('logging a set puts the rest where the dials were', (
    tester,
  ) async {
    await pump(tester);
    await logSet(tester);

    expect(heading('Rest'), findsOneWidget);
    expect(find.text('1:30'), findsOneWidget);
    expect(find.text('Next: set 2, 62.5 kg for 8.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(slab('−30 s'));
    await tester.pumpAndSettle();
    expect(find.text('1:00'), findsOneWidget);

    await tester.tap(slab('Start set 2'));
    await tester.pumpAndSettle();
    expect(heading('$lift, set 2 of 3'), findsOneWidget);
    expect(find.textContaining('Rest 1:'), findsNothing);
    expect(slab('Rest 1:00'), findsOneWidget, reason: 'over, not hidden');
  });

  testWidgets('a square pressed during a rest puts the dials back, and the '
      'rest goes on', (tester) async {
    await pump(tester);
    await logSet(tester);
    final before = tester.getTopLeft(square(lift, 'set 1'));
    await take(tester, lift, 'set 1');
    expect(
      tester.getTopLeft(square(lift, 'set 1')),
      before,
      reason: 'the sheet does not move under the finger',
    );

    expect(heading('$lift, set 1 of 3, logged'), findsOneWidget);
    expect(find.text('Rest 1:30'), findsOneWidget, reason: 'in the header');
    // And what the set is pressed for can be done.
    await tester.tap(find.byTooltip('Fewer reps'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '7'), findsOneWidget);

    await tester.tap(find.text('Rest 1:30'));
    await tester.pumpAndSettle();
    expect(heading('Rest'), findsOneWidget);

    await take(tester, lift, 'set 3');
    await tester.tap(slab('Show rest'));
    await tester.pumpAndSettle();
    expect(find.text('Next: set 3, 62.5 kg for 8.'), findsOneWidget);
  });

  testWidgets('it can be started by hand, for as long as the lift is rested', (
    tester,
  ) async {
    await pump(
      tester,
      lengths: InMemoryRestLengths(<String, Duration>{
        lift.toLowerCase(): const Duration(minutes: 3),
      }),
    );
    await tester.tap(slab('Rest 3:00'));
    await tester.pumpAndSettle();
    expect(heading('Rest'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    expect(slab('Start set 1'), findsOneWidget);
  });

  testWidgets('over, it says so and counts up, with nothing to add to', (
    tester,
  ) async {
    await pump(
      tester,
      resting: true,
      rested: const Duration(minutes: 2, seconds: 12),
    );
    expect(heading('Rest over'), findsOneWidget);
    expect(find.text('+0:42'), findsOneWidget);
    expect(slab('+30 s'), findsNothing);
    expect(slab('Start set 1'), findsOneWidget);
  });

  testWidgets('over while the dials are up, it leaves the header', (
    tester,
  ) async {
    await pump(tester);
    await logSet(tester);
    await tester.tap(slab('−30 s'));
    await tester.tap(slab('−30 s'));
    await tester.tap(slab('−30 s'));
    await tester.pump();
    await take(tester, lift, 'set 2');
    await tester.pump(const Duration(seconds: 1));

    expect(find.textContaining('Rest 0:'), findsNothing);
    expect(slab('Show rest'), findsNothing);
    expect(slab('Log set'), findsOneWidget);
  });

  testWidgets('the lift that is next can be swapped while resting', (
    tester,
  ) async {
    await pump(tester);
    await logSet(tester);
    expect(find.byTooltip('Swap this out'), findsOneWidget);
    await liftMenu(tester, 'Add a set');
    expect(heading('Rest'), findsOneWidget, reason: 'still resting');
    expect(sheetLines(tester).single.squares, hasLength(4));
  });
}

InMemorySessionRecorder? _recorder;
