import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'support/live_run.dart';

/// Live heart rate while a run is recorded: shown when there is one, and never
/// missed when there is not.
void main() {
  Future<LiveRun> open(
    WidgetTester tester, {
    LiveHeart heart = const HeartOff(),
    PlannedSession? session,
  }) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final LiveRun run = LiveRun()..beat(heart);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RecordingScreen(
          recorder: run,
          plannedSession: session,
          paces: session == null ? null : livePaces,
          onCancel: () {},
        ),
      ),
    );
    await run.run(tester, const Duration(minutes: 5));
    return run;
  }

  final Finder row = find.text('Heart rate');
  final Finder figure = find.byType(LeadingFigure);
  List<String> labels(WidgetTester tester) => tester
      .widget<RunRows>(find.byType(RunRows).first)
      .rows
      .map((RunRow r) => r.label)
      .toList();

  testWidgets('a reading is a row of its own, and follows the sensor', (
    tester,
  ) async {
    final LiveRun run = await open(tester, heart: const HeartReading(152));
    expect(row, findsOneWidget);
    expect(find.text('152 bpm'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Heart rate, 152 beats per minute'),
      findsOneWidget,
    );

    run.beat(const HeartReading(153));
    await tester.pump();
    await tester.pump();
    expect(find.text('153 bpm'), findsOneWidget);
    expect(find.text('152 bpm'), findsNothing);
    await run.stop();
  });

  testWidgets('a lost sensor is two dashes, and nothing moves', (tester) async {
    final LiveRun run = await open(tester, heart: const HeartReading(152));
    final Offset before = tester.getTopLeft(row);
    run.beat(const HeartLost());
    await tester.pump();
    await tester.pump();
    expect(find.text('--'), findsOneWidget);
    expect(find.text('152 bpm'), findsNothing);
    expect(find.bySemanticsLabel('Heart rate, no reading'), findsOneWidget);
    expect(tester.getTopLeft(row), before);

    run.beat(const HeartReading(149));
    await tester.pump();
    await tester.pump();
    expect(find.text('149 bpm'), findsOneWidget);
    await run.stop();
  });

  for (final (String name, LiveHeart heart) in const <(String, LiveHeart)>[
    ('with nothing to measure it', HeartOff()),
    ('still waiting for a first reading', HeartWaiting()),
  ]) {
    testWidgets('$name, the screen is whole and says nothing about it', (
      tester,
    ) async {
      final LiveRun run = await open(tester, heart: heart);
      expect(
        find.textContaining(RegExp('heart', caseSensitive: false)),
        findsNothing,
      );
      expect(
        find.textContaining(RegExp('unavailable', caseSensitive: false)),
        findsNothing,
      );
      expect(find.bySemanticsLabel(RegExp('[Hh]eart')), findsNothing);
      expect(labels(tester), <String>['Pace /km', 'Average /km']);
      // No gap where it would be: the figures end where the panel does.
      final double foot = tester
          .getRect(find.widgetWithText(PillButton, 'Pause'))
          .top;
      final double last = tester.getRect(find.byType(RunRows).first).bottom;
      expect(foot - last, lessThan(48));
      await run.stop();
    });
  }

  testWidgets('the first reading adds the row, with no figure lost', (
    tester,
  ) async {
    final LiveRun run = await open(tester, heart: const HeartWaiting());
    run.beat(const HeartReading(131));
    for (int i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
    expect(labels(tester), <String>['Pace /km', 'Average /km', 'Heart rate']);
    expect(
      tester.getRect(row).bottom,
      lessThan(tester.getRect(find.widgetWithText(PillButton, 'Pause')).top),
    );
    await run.stop();
  });

  testWidgets('Finish stops the sensor, and nothing moves while it saves', (
    tester,
  ) async {
    final LiveRun run = await open(tester, heart: const HeartReading(152));
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 300));
    final Offset heartAt = tester.getTopLeft(row);
    final Rect figureAt = tester.getRect(figure);

    run.saving = Completer<void>();
    await tester.tap(find.text('Finish'));
    run.beat(const HeartOff());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Saving your run'), findsOneWidget);
    expect(tester.getTopLeft(row), heartAt);
    expect(tester.getRect(figure), figureAt);
    run.saving!.complete();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('each figure is one sentence with its unit', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final LiveRun run = await open(tester, heart: const HeartReading(152));
    for (final String said in <String>[
      r'^Distance, \d+\.\d\d kilometres$',
      r'^Pace, \d+ minutes( \d+ seconds?)? a kilometre$',
      r'^Average, \d+ minutes( \d+ seconds?)? a kilometre$',
      r'^Time, 5 minutes( \d+ seconds?)?$',
      r'^Heart rate, 152 beats per minute$',
    ]) {
      expect(find.bySemanticsLabel(RegExp(said)), findsOneWidget, reason: said);
    }
    await run.stop();
    handle.dispose();
  });

  testWidgets('and so is each on a session of reps', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final LiveRun run = await open(
      tester,
      heart: const HeartReading(152),
      session: liveSession(SessionKind.threshold, 8000),
    );
    for (final String said in <String>[
      r'^Distance, \d+\.\d\d kilometres$',
      r'^Pace, \d+ minutes( \d+ seconds?)? a kilometre$',
      r'^Finding your pace\.$|^Pick it up\. |^On pace\. |^Ease off\. |^No faster than |^Hold ',
      r'^Left in the warm-up, .+ (kilo)?metres$',
      r'^Then, Rep 1 of \d+$',
      r'^Heart rate, 152 beats per minute$',
    ]) {
      expect(find.bySemanticsLabel(RegExp(said)), findsOneWidget, reason: said);
    }
    await run.stop();
    handle.dispose();
  });
}
