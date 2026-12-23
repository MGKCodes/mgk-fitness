import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/domain/run_recorder.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;
import 'support/live_run.dart';
import 'support/recorded_run.dart';

/// Skip, on the running screen: where it is, when it is not, how it is taken
/// back, and that the run is recorded the same whether it was pressed or not.
void main() {
  setUpAll(loadInter);

  final PlannedSession threshold = liveSession(SessionKind.threshold, 8000);
  final Duration repPace = Duration(
    seconds: bandFor(
      SessionKind.threshold,
      livePaces,
    )!.middle.secondsPerKilometer.round(),
  );

  Future<void> open(
    WidgetTester tester,
    RunRecorder run, {
    PlannedSession? session,
    double? race,
    Size size = const Size(393, 852),
    double text = 1,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(
          recorder: run,
          plannedSession: session,
          raceMeters: race,
          paces: livePaces,
          onCancel: () {},
        ),
      ),
    );
  }

  String title(WidgetTester tester) =>
      tester.widget<RunningHeader>(find.byType(RunningHeader)).title;

  Finder button(String label) => find.widgetWithText(PillButton, label);

  testWidgets('it goes to the next step, and can be taken back', (
    tester,
  ) async {
    final LiveRun run = LiveRun(pace: repPace);
    await open(tester, run, session: threshold);
    await run.run(tester, const Duration(minutes: 1));
    expect(title(tester), 'Warm up');

    await tester.tap(button('Skip'));
    await tester.pump();
    expect(title(tester), 'Rep 1 of 4');
    expect(find.text('1.00 km'), findsWidgets);

    // The second tap of a double tap lands on Undo, and is not one.
    await tester.tap(button('Undo'));
    await tester.pump();
    expect(title(tester), 'Rep 1 of 4');

    await tester.pump(kSkipSettles);
    await tester.tap(button('Undo'));
    await tester.pump();
    expect(title(tester), 'Warm up');
    expect(button('Skip'), findsOneWidget);
    await run.stop();
  });

  testWidgets('after a few seconds it is Skip again, named for the step', (
    tester,
  ) async {
    final LiveRun run = LiveRun(
      pace: repPace,
      // The runner stands still from here, so only a skip moves a step.
      lasting: const Duration(minutes: 1),
    );
    await open(tester, run, session: threshold);
    await run.run(tester, const Duration(minutes: 1));
    await tester.tap(button('Skip'));
    await tester.pump();
    await tester.pump(kUndoSkipFor);
    await tester.pump();
    expect(button('Undo'), findsNothing);
    await tester.tap(button('Skip rep'));
    await tester.pump(kUndoSkipFor);
    await tester.pump();
    expect(title(tester), 'Jog after rep 1');
    expect(button('Skip jog'), findsOneWidget);
    await run.stop();
  });

  testWidgets('on the last step Lap has its place back', (tester) async {
    final LiveRun run = LiveRun(
      pace: repPace,
      // The runner stands still from here, so only a skip moves a step.
      lasting: const Duration(minutes: 1),
    );
    await open(tester, run, session: threshold);
    await run.run(tester, const Duration(minutes: 1));
    for (int i = 0; i < 9; i++) {
      expect(button('Lap'), findsNothing);
      await tester.tap(find.textContaining('Skip'));
      await tester.pump(kUndoSkipFor);
      await tester.pump();
    }
    expect(title(tester), 'Cool down');
    expect(find.textContaining('Skip'), findsNothing);
    expect(button('Lap'), findsOneWidget);
    await run.stop();
  });

  testWidgets('Lap is on the opened panel while Skip is there', (tester) async {
    final LiveRun run = LiveRun(pace: repPace);
    await open(tester, run, session: threshold);
    await run.run(tester, const Duration(minutes: 12));
    await tester.drag(find.text('Pace /km'), const Offset(0, -420));
    await run.run(tester, const Duration(seconds: 90));
    await tester.ensureVisible(button('Lap'));
    await tester.pump();
    await tester.tap(button('Lap'));
    await run.run(tester, const Duration(seconds: 9));
    expect(find.text('Laps'), findsOneWidget);
    await run.stop();
  });

  for (final (String what, PlannedSession? session, double? race)
      in <(String, PlannedSession?, double?)>[
        ('a free run', null, null),
        ('one steady run', liveSession(SessionKind.easy, 5000), null),
        ('a race', null, 21097.5),
      ]) {
    testWidgets('$what has no Skip', (tester) async {
      final LiveRun run = LiveRun();
      await open(tester, run, session: session, race: race);
      await run.run(tester, const Duration(minutes: 1));
      expect(find.textContaining('Skip'), findsNothing);
      expect(button('Lap'), findsOneWidget);
      await run.stop();
    });
  }

  for (final (Size size, double text) in <(Size, double)>[
    (const Size(320, 568), 1),
    (const Size(320, 568), 1.5),
    (const Size(852, 393), 1),
  ]) {
    testWidgets('it is 64 tall at $size, text $text', (tester) async {
      final LiveRun run = LiveRun(pace: repPace);
      await open(tester, run, session: threshold, size: size, text: text);
      await run.run(tester, const Duration(minutes: 13));
      expect(tester.takeException(), isNull);
      final Size drawn = tester.getSize(button('Skip rep'));
      expect(drawn.height, greaterThanOrEqualTo(64));
      expect(
        tester.getBottomLeft(button('Skip rep')).dy,
        lessThan(size.height),
      );
      await run.stop();
    });
  }

  for (final Size size in const <Size>[Size(852, 393), Size(667, 375)]) {
    testWidgets('on its side at $size nothing shows of the panel until it is '
        'scrolled', (tester) async {
      final LiveRun run = LiveRun(pace: repPace);
      await open(tester, run, session: threshold, size: size);
      await run.run(tester, const Duration(minutes: 13));
      final Finder lap = find.byType(LapButton, skipOffstage: false);
      final Rect room = tester.getRect(find.byType(ListView));
      expect(tester.getTopLeft(lap).dy, greaterThanOrEqualTo(room.bottom));
      await tester.drag(find.byType(ListView), const Offset(0, -140));
      await tester.pump();
      expect(tester.getTopLeft(lap).dy, lessThan(room.bottom));
      await run.stop();
    });
  }

  testWidgets('what is recorded is the same with and without skips', (
    tester,
  ) async {
    RecordingScreen screen(RunRecorder recorder) => RecordingScreen(
      recorder: recorder,
      plannedSession: recordedSession,
      paces: livePaces,
    );
    final List<Object> without = await recordedRun(tester, build: screen);
    int skips = 0;
    final List<Object> skipping = await recordedRun(
      tester,
      build: screen,
      whileRunning: () async {
        // On the last step there is nothing left to skip to.
        if (title(tester) == 'Cool down') return;
        await tester.tap(find.textContaining('Skip'));
        await tester.pump();
        skips++;
        expect(button('Undo'), findsOneWidget);
      },
    );
    expect(skips, 5);
    expect(skipping, without);
  });
}
