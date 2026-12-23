import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/recording/presentation/finished_pieces.dart';
import 'package:mgk_run/src/features/recording/presentation/route_map.dart';
import 'package:mgk_run/src/features/recording/presentation/run_map_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/run_summary_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// Heart rate and active energy on a finished run: shown when measured, and
/// when not, no trace that they could have been.
void main() {
  final at = DateTime(2026, 12, 20, 8);

  RunSummary run({
    RunHeart? heart,
    int? typedHr,
    double? estimate,
    int splits = 3,
    List<RunPoint> points = const <RunPoint>[],
  }) => RunSummary(
    startedAt: at,
    duration: const Duration(minutes: 42, seconds: 49),
    distanceMeters: 8020,
    avgPaceSecondsPerKm: 320,
    avgHr: typedHr,
    caloriesEst: estimate,
    heart: heart,
    points: points,
    splits: <RunSplit>[
      for (var i = 1; i <= splits; i++)
        RunSplit(
          index: i,
          distanceMeters: 1000,
          duration: Duration(seconds: 310 + i),
        ),
    ],
  );

  Future<void> pump(
    WidgetTester tester,
    RunSummary run, {
    UnitSystem unit = UnitSystem.metric,
  }) async {
    tester.view
      ..physicalSize = const Size(393, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.dark,
        home: RunSummaryScreen(summary: run, unit: unit),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Everything written on the screen, top to bottom.
  List<String> words(WidgetTester tester) => <String>[
    for (final Text text in tester.widgetList<Text>(find.byType(Text)))
      text.data ?? text.textSpan?.toPlainText() ?? '',
  ];

  const full = RunHeart(
    averageBpm: 152,
    maximumBpm: 171,
    activeKilocalories: 612.4,
    splitBpm: <int, int>{1: 144, 2: 153, 3: 158},
  );

  testWidgets('every figure is there, and said with its unit', (tester) async {
    await pump(tester, run(heart: full));

    expect(find.text('152 bpm'), findsOneWidget);
    expect(find.text('171 bpm'), findsOneWidget);
    expect(find.text('Active energy'), findsOneWidget);
    expect(find.text('612 kcal'), findsOneWidget);
    for (final said in <String>[
      'Distance, 8.02 kilometres',
      'Time, 42 minutes 49 seconds',
      'Average pace, 5 minutes 20 seconds a kilometre',
      'Average heart rate, 152 beats per minute',
      'Max heart rate, 171 beats per minute',
      'Active energy, 612 kilocalories',
      'Kilometre 2, 5 minutes 12 seconds a kilometre, '
          'average heart rate 153 beats per minute',
    ]) {
      expect(find.bySemanticsLabel(said), findsOneWidget, reason: said);
    }
  });

  testWidgets('in miles, for a runner who runs in miles', (tester) async {
    await pump(tester, run(heart: full), unit: UnitSystem.imperial);

    expect(find.bySemanticsLabel('Distance, 4.98 miles'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Average pace, 8 minutes 35 seconds a mile'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Average heart rate, 152 beats per minute'),
      findsOneWidget,
    );
  });

  testWidgets('any one of them can be missing on its own', (tester) async {
    await pump(
      tester,
      run(heart: const RunHeart(maximumBpm: 171, activeKilocalories: 612)),
    );
    expect(find.textContaining('152'), findsNothing);
    expect(find.text('171 bpm'), findsOneWidget);
    expect(find.text('612 kcal'), findsOneWidget);

    await pump(
      tester,
      run(heart: const RunHeart(averageBpm: 152, activeKilocalories: 612)),
    );
    expect(find.text('152 bpm'), findsOneWidget);
    expect(find.text('Max heart rate'), findsNothing);
    expect(find.text('612 kcal'), findsOneWidget);

    await pump(
      tester,
      run(heart: const RunHeart(averageBpm: 152, maximumBpm: 171)),
    );
    expect(find.text('152 bpm'), findsOneWidget);
    expect(find.text('171 bpm'), findsOneWidget);
    expect(find.text('Active energy'), findsNothing);

    // Energy with no heart rate at all is what a phone with no sensor gives.
    await pump(tester, run(heart: const RunHeart(activeKilocalories: 612)));
    expect(find.textContaining('bpm'), findsNothing);
    expect(find.text('612 kcal'), findsOneWidget);
  });

  testWidgets('with nothing measured there is nothing about it, and no gap', (
    tester,
  ) async {
    await pump(tester, run());

    for (final String line in words(tester)) {
      expect(
        line.toLowerCase(),
        isNot(
          anyOf(
            contains('bpm'),
            contains('heart'),
            contains('kcal'),
            contains('energy'),
            contains('calories'),
            contains('unavailable'),
            contains('—'),
          ),
        ),
      );
    }
    expect(find.byType(FiguresTable), findsNothing);
    // What comes next is one section's space under the figures.
    final double figures = tester.getRect(find.byType(FigureLine)).bottom;
    final double next = tester.getRect(find.text('Splits')).top;
    expect(next - figures, lessThan(32));
  });

  testWidgets('energy that rounds to nought is not a figure', (tester) async {
    await pump(tester, run(heart: const RunHeart(activeKilocalories: 0.3)));
    expect(find.textContaining('kcal'), findsNothing);
  });

  testWidgets('a heart rate the runner typed is the one shown', (tester) async {
    await pump(tester, run(heart: full, typedHr: 148));
    expect(find.text('148 bpm'), findsOneWidget);
    expect(find.text('152 bpm'), findsNothing);
    // The most that was measured can be under the average that was typed.
    expect(find.text('Max heart rate'), findsNothing);
  });

  testWidgets('measured energy takes the place of the estimate', (
    tester,
  ) async {
    await pump(tester, run(heart: full, estimate: 580));
    expect(find.text('612 kcal'), findsOneWidget);
    expect(find.text('580 kcal'), findsNothing);

    await pump(tester, run(estimate: 580));
    expect(find.text('Calories (estimate)'), findsOneWidget);
    expect(find.text('580 kcal'), findsOneWidget);
  });

  testWidgets('a split with no average has an empty cell', (tester) async {
    await pump(
      tester,
      run(heart: const RunHeart(averageBpm: 152, splitBpm: <int, int>{1: 144})),
    );
    expect(find.text('144'), findsOneWidget);
    expect(find.text('bpm'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Kilometre 1, 5 minutes 11 seconds a kilometre, '
        'average heart rate 144 beats per minute',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Kilometre 2, 5 minutes 12 seconds a kilometre'),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
    expect(find.text('—'), findsNothing);
  });

  testWidgets('and with no averages the table has no column for them', (
    tester,
  ) async {
    await pump(tester, run(heart: const RunHeart(averageBpm: 152)));
    expect(find.text('152 bpm'), findsOneWidget);
    expect(find.text('Splits'), findsOneWidget);
    expect(find.text('bpm'), findsNothing);
  });

  testWidgets('the map opens over the whole screen, and closes again', (
    tester,
  ) async {
    await pump(
      tester,
      run(
        points: <RunPoint>[
          for (var i = 0; i <= 21; i++)
            RunPoint(
              latitude: 0,
              longitude: i * 0.001,
              accuracyMeters: 5,
              timestamp: at.add(Duration(seconds: i * 5)),
            ),
        ],
      ),
    );
    expect(tester.widget<RouteMap>(find.byType(RouteMap)).interactive, isFalse);

    await tester.tap(find.bySemanticsLabel('Open the map of your route'));
    await tester.pumpAndSettle();
    expect(find.byType(RunMapScreen), findsOneWidget);
    expect(tester.widget<RouteMap>(find.byType(RouteMap)).interactive, isTrue);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(RunMapScreen), findsNothing);
    expect(find.text('Run summary'), findsOneWidget);
  });
}
