import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/folded_splits.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/route_map.dart';
import 'package:mgk_run/src/features/recording/presentation/run_map_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/running_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/finished_runs.dart';
import '../plates/plate.dart' show loadInter;
import 'support/live_run.dart';

/// Splits a mile each for a runner in miles, wherever a split is shown, and for
/// a runner in kilometres what there was before.
///
/// How a run is cut is in `shown_splits_test.dart`. This is what is drawn.
void main() {
  Future<void> open(
    WidgetTester tester,
    RunSummary run, {
    UnitSystem unit = UnitSystem.imperial,
    Size size = const Size(393, 3000),
    double text = 1,
  }) async {
    await loadInter();
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.dark,
        home: RunSummaryScreen(summary: run, unit: unit),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> showAll(WidgetTester tester) async {
    final Finder more = find.textContaining('Show all');
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
  }

  final RunSummary half = asRecorded(halfMarathon(), 5);

  testWidgets('the finished page counts miles', (tester) async {
    await open(tester, half);

    // 21.69 km is 13.47 mi. The quickest kilometres are the third to the fifth
    // and the slowest the last few.
    expect(find.text('Show all 14 splits'), findsOneWidget);
    expect(find.text('mile 3'), findsOneWidget);
    expect(find.text('mile 13'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\bkm\b')), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'^Fastest, mile 3, .* a mile$')),
      findsOneWidget,
    );

    await showAll(tester);
    expect(find.text('mile'), findsOneWidget, reason: 'the column');
    expect(find.text('0.47 mi'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'^Mile 1, 8 minutes \d+ seconds a mile, '
          r'average heart rate 150 beats per minute$',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^Last 0\.47 miles, ')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('[Kk]ilometre')), findsNothing);
  });

  testWidgets('and so do the pins, on the page and on the full map', (
    tester,
  ) async {
    await open(tester, half);
    RouteMap map() => tester.widget<RouteMap>(find.byType(RouteMap));
    List<String?> pins() => <String?>[
      for (final Tooltip tip in tester.widgetList<Tooltip>(
        find.descendant(
          of: find.byType(RouteMap),
          matching: find.byType(Tooltip),
        ),
      ))
        tip.message,
    ];
    expect(map().splitMarkers, hasLength(13));
    expect(pins(), isNotEmpty);
    expect(pins(), everyElement(startsWith('mile ')));

    await tester.tap(find.bySemanticsLabel('Open the map of your route'));
    await tester.pumpAndSettle();
    expect(find.byType(RunMapScreen), findsOneWidget);
    expect(map().splitMarkers, hasLength(13));
    expect(pins(), everyElement(startsWith('mile ')));
  });

  testWidgets('a run with no route has no splits, rather than guessed ones', (
    tester,
  ) async {
    final RunSummary run = easyRun(heart: measured, route: false);
    expect(run.splits, isNotEmpty);
    await open(tester, run);
    expect(find.text('Splits'), findsNothing);
    expect(find.byType(FoldedSplits), findsNothing);
    expect(find.text('152 bpm'), findsOneWidget);

    await open(tester, run, unit: UnitSystem.metric);
    expect(find.text('Splits'), findsOneWidget);
  });

  testWidgets('a runner in kilometres sees the stored splits as they were', (
    tester,
  ) async {
    // This one's trace is not the length of its splits, so a table cut from it
    // would not be this one.
    final RunSummary run = halfMarathon();
    await open(tester, run, unit: UnitSystem.metric);
    final FoldedSplits shown = tester.widget(find.byType(FoldedSplits));
    expect(shown.splits, same(run.splits));
    expect(shown.heartRates, same(run.heart!.splitBpm));
    expect(find.text('Show all 22 splits'), findsOneWidget);
    expect(find.text('km 5'), findsOneWidget);
    expect(find.text('km 21'), findsOneWidget);

    await showAll(tester);
    for (final RunSplit split in run.splits.take(21)) {
      final Pace pace = Pace.secondsPerKilometer(
        split.duration.inSeconds.toDouble(),
      );
      expect(find.text(pace.format(UnitSystem.metric)), findsWidgets);
      expect(
        find.bySemanticsLabel(RegExp('^Kilometre ${split.index}, ')),
        findsOneWidget,
      );
    }
    expect(find.text('0.69 km'), findsOneWidget);
    expect(find.textContaining('mile'), findsNothing);
  });

  testWidgets('a 5K race is in miles, and a half keeps its checkpoints', (
    tester,
  ) async {
    await open(tester, fiveK);
    for (final String mark in <String>['1 mi', '2 mi', 'Finish']) {
      expect(find.text(mark), findsOneWidget);
    }
    expect(find.text('0.6 mi'), findsNothing);

    await open(tester, fiveK, unit: UnitSystem.metric);
    for (final String mark in <String>['1K', '2K', '3K', '4K', 'Finish']) {
      expect(find.text(mark), findsOneWidget);
    }

    await open(tester, asRecorded(halfMarathon(race: official), 5));
    for (final String mark in <String>['3.1 mi', '6.2 mi', '9.3 mi']) {
      expect(find.text(mark), findsOneWidget);
    }
  });

  for (final (Size size, double text) in <(Size, double)>[
    (const Size(320, 568), 1),
    (const Size(320, 568), 1.5),
    (const Size(393, 852), 1.5),
    (const Size(430, 932), 1),
    (const Size(852, 393), 1),
  ]) {
    testWidgets('it fits ${size.width.toInt()} wide at $text', (tester) async {
      await open(tester, half, size: size, text: text);
      await showAll(tester);
      await tester.ensureVisible(find.text('0.47 mi'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('while running', () {
    Future<List<LiveSplits>> panelAfter(
      WidgetTester tester,
      UnitSystem unit,
    ) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final LiveRun run = LiveRun();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: RecordingScreen(recorder: run, unit: unit, onCancel: () {}),
        ),
      );
      // 5:30 a kilometre, so 3.6 km and 2.3 mi.
      await run.run(tester, const Duration(minutes: 10));
      await tester.tap(find.text('Lap'));
      await run.run(tester, const Duration(minutes: 10));
      await tester.drag(find.text('Distance'), const Offset(0, -420));
      await run.run(tester, const Duration(seconds: 9));
      final List<LiveSplits> tables = tester
          .widgetList<LiveSplits>(find.byType(LiveSplits))
          .toList();
      await run.stop();
      await tester.pumpWidget(const SizedBox.shrink());
      return tables;
    }

    testWidgets('the panel counts miles for a runner in miles', (tester) async {
      final tables = await panelAfter(tester, UnitSystem.imperial);
      expect(tables.map((t) => t.name), <String>['Lap', 'Split']);
      final List<RunSplit> splits = tables.last.splits;
      expect(splits, hasLength(3));
      expect(splits[0].distanceMeters, metersPerMile);
      expect(splits[1].distanceMeters, metersPerMile);
      expect(splits[2].distanceMeters, lessThan(metersPerMile));
      expect(splits[0].duration.inSeconds, closeTo(531, 6));
      // A lap is as long as the runner made it.
      expect(tables.first.splits.single.distanceMeters, closeTo(1818, 40));
    });

    testWidgets('and kilometres for one in kilometres', (tester) async {
      final tables = await panelAfter(tester, UnitSystem.metric);
      expect(tables.last.splits, hasLength(4));
      expect(tables.last.splits.first.distanceMeters, 1000);
    });
  });
}
