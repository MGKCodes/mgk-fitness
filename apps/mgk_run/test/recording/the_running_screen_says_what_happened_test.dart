import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../plates/plate.dart' show loadInter;
import 'support/live_run.dart';

/// What the running screen tells somebody who is not reading it closely: that
/// the pace has left its range, that the run is paused, what a skip skipped,
/// and how far through the warm-up they are.
void main() {
  setUpAll(loadInter);

  final PlannedSession threshold = liveSession(SessionKind.threshold, 8000);
  final Duration repPace = Duration(
    seconds: bandFor(
      SessionKind.threshold,
      livePaces,
    )!.middle.secondsPerKilometer.round(),
  );

  Future<void> open(WidgetTester tester, LiveRun run) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(
          recorder: run,
          plannedSession: threshold,
          paces: livePaces,
          onCancel: () {},
        ),
      ),
    );
  }

  List<String> recordHaptics(WidgetTester tester) {
    final List<String> fired = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          fired.add((call.arguments as String?) ?? 'vibrate');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return fired;
  }

  LeadingFigure figure(WidgetTester tester) =>
      tester.widget<LeadingFigure>(find.byType(LeadingFigure));
  Finder button(String label) => find.widgetWithText(PillButton, label);

  testWidgets('a pace outside its range buzzes once, and not while it lasts', (
    tester,
  ) async {
    final List<String> fired = recordHaptics(tester);
    // A warm-up run at the pace of the reps: too fast for it.
    final LiveRun run = LiveRun(pace: repPace);
    await open(tester, run);

    await run.run(tester, const Duration(minutes: 4));
    expect(figure(tester).line, startsWith('Ease off.'));
    expect(fired.where((String h) => h == 'vibrate'), hasLength(1));

    await run.run(tester, const Duration(minutes: 2));
    expect(figure(tester).line, startsWith('Ease off.'));
    expect(
      fired.where((String h) => h == 'vibrate'),
      hasLength(1),
      reason: 'once as it goes, not for as long as it stays out',
    );

    // The rep is run at its own pace, and a step in its range says nothing.
    await tester.tap(button('Skip'));
    await tester.pump(kUndoSkipFor);
    await tester.pump();
    fired.clear();
    await run.run(tester, const Duration(minutes: 2));
    expect(figure(tester).line, startsWith('On pace.'));
    expect(fired.where((String h) => h == 'vibrate'), isEmpty);
    await run.stop();
  });

  testWidgets('paused, the pace stands back and the line says so', (
    tester,
  ) async {
    final LiveRun run = LiveRun(pace: repPace);
    await open(tester, run);
    await run.run(tester, const Duration(minutes: 4));
    expect(figure(tester).absent, isFalse);

    await tester.tap(button('Pause'));
    await tester.pump();
    await tester.pump();
    expect(figure(tester).absent, isTrue);
    expect(figure(tester).line, startsWith('Paused. '));
    expect(figure(tester).line, isNot(contains('Ease off')));

    await tester.tap(button('Resume'));
    await tester.pump();
    await tester.pump();
    expect(figure(tester).absent, isFalse);
    expect(figure(tester).line, isNot(contains('Paused')));
    await run.stop();
  });

  testWidgets('a skip says what it skipped for as long as it can be undone', (
    tester,
  ) async {
    final LiveRun run = LiveRun(
      pace: repPace,
      // The runner stands still from here, so only a skip moves a step.
      lasting: const Duration(minutes: 1),
    );
    await open(tester, run);
    await run.run(tester, const Duration(minutes: 1));

    await tester.tap(button('Skip'));
    await tester.pump();
    expect(figure(tester).line, 'Warm-up skipped. Undo for 6 seconds.');

    await tester.pump(kUndoSkipFor);
    await tester.pump();
    expect(figure(tester).line, isNot(contains('skipped')));

    await tester.tap(button('Skip rep'));
    await tester.pump();
    expect(figure(tester).line, 'Rep 1 skipped. Undo for 6 seconds.');
    await tester.pump(kSkipSettles);
    await tester.tap(button('Undo'));
    await tester.pump();
    expect(figure(tester).line, isNot(contains('skipped')));
    await run.stop();
  });

  testWidgets('the warm-up moves the bar: an end of its own before the reps', (
    tester,
  ) async {
    final LiveRun run = LiveRun(pace: repPace);
    await open(tester, run);
    await run.run(tester, const Duration(minutes: 4));

    SegmentProgress bar() =>
        tester.widget<SegmentProgress>(find.byType(SegmentProgress));
    expect(bar().total, 4);
    expect(bar().completed, 0);
    expect(bar().lead, inExclusiveRange(0.2, 1));
    expect(bar().tail, 0);

    await tester.tap(button('Skip'));
    await tester.pump();
    expect(bar().lead, 1);
    await run.stop();
  });
}
