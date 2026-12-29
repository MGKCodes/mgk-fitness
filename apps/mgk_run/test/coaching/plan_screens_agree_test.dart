import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/prescribed_distance.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_arc_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_block_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_reveal_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_volume_line.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_calendar.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../plates/plate.dart' show loadInter;

/// The Plan tab, the calendar and the block draw the same weeks, so where one
/// of them says how far a week is the others have to say the same.
void main() {
  setUpAll(loadInter);
  final start = DateTime(2026, 12, 7); // a Monday

  StoredPlan planOf(int weeks) {
    final profile = RunnerProfile(
      goalDistanceMeters: 21097.5,
      eventDate: addDays(start, weeks * 7 - 1),
      currentWeeklyMeters: 30000,
      longestRecentMeters: 12000,
      daysPerWeek: 4,
      availableWeekdays: const <int>{2, 4, 6, 7},
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: const Duration(minutes: 23),
    );
    return StoredPlan(
      id: '$weeks',
      profile: profile,
      skeleton: buildSkeleton(profile, now: start),
      startDate: start,
    );
  }

  /// A big week over few days, none longer than the long run, so the days come
  /// to far less than the arc asked for.
  final fewDays = () {
    final profile = RunnerProfile(
      goalDistanceMeters: 42195,
      eventDate: addDays(start, 16 * 7 - 1),
      currentWeeklyMeters: 80000,
      longestRecentMeters: 32000,
      daysPerWeek: 3,
      availableWeekdays: const <int>{1, 2, 4, 6, 7},
    );
    return StoredPlan(
      id: 'few days',
      profile: profile,
      skeleton: buildSkeleton(profile, now: start),
      startDate: start,
    );
  }();

  const rhythmProfile = RunnerProfile(
    currentWeeklyMeters: 30000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: <int>{2, 4, 6, 7},
    commitments: <PlanCommitment>[
      PlanCommitment(weekday: DateTime.saturday, label: 'parkrun'),
    ],
  );
  final rhythm = StoredPlan(
    id: 'rhythm',
    profile: rhythmProfile,
    skeleton: buildSkeleton(rhythmProfile, now: start),
    startDate: start,
  );

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(393, 852),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: page));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  double sumOfDays(WeekCalendar week) => <double>[
    for (var day = 1; day <= 7; day++)
      if (day != week.raceWeekday)
        if (week.week.runOn(day) case final PlannedSession run)
          prescribedValue(run.distanceMeters, week.unit),
  ].fold<double>(0, (sum, far) => sum + far);

  for (final (String name, StoredPlan plan) in <(String, StoredPlan)>[
    ('12 weeks', planOf(12)),
    ('105 weeks', planOf(105)),
    ('a rhythm', rhythm),
  ]) {
    for (final unit in UnitSystem.values) {
      testWidgets('$name in ${unit.distanceSuffix}: every calendar heading is '
          'the sum of the days under it', (tester) async {
        // Tall enough to lay out every week of the longest.
        await show(
          tester,
          PlanCalendarScreen(
            plan: plan,
            weeks: const <int, TrainingWeek>{},
            now: start,
            unit: unit,
          ),
          size: const Size(393, 24000),
        );
        final weeks = tester
            .widgetList<WeekCalendar>(find.byType(WeekCalendar))
            .toList();
        expect(weeks, hasLength(plan.skeleton.weeks.length));
        for (final week in weeks) {
          final said = RegExp(
            '([0-9.]+) ${unit.distanceSuffix}',
          ).firstMatch(week.subtitle!)!.group(1)!;
          expect(double.parse(said), sumOfDays(week), reason: week.title);
        }
      });
    }
  }

  /// A week the runner has changed: shorter than the plan's own.
  TrainingWeek changed(StoredPlan plan, int index) {
    final week = draftWeekFor(plan, plan.skeleton.weeks[index - 1]);
    return TrainingWeek(
      skeletonIndex: index,
      sessions: <PlannedSession>[
        for (final (i, s) in week.sessions.indexed)
          i == 0
              ? PlannedSession(
                  weekday: s.weekday,
                  kind: SessionKind.easy,
                  distanceMeters: 3000,
                )
              : s,
      ],
    );
  }

  int longOf(WeekCalendar drawn) {
    if (drawn.raceWeekday != null) return 0;
    final runs = drawn.week.runs;
    final long = runs.where((s) => s.kind == SessionKind.long).firstOrNull;
    final meters = long?.distanceMeters ?? drawn.week.longRunMeters;
    return prescribedValue(meters, drawn.unit).toInt();
  }

  /// The two figures of each row of a table of weeks, by week number.
  Map<int, (int, int)> rowsOf(WidgetTester tester) => <int, (int, int)>{
    for (final table in tester.widgetList<RuledTable>(find.byType(RuledTable)))
      for (final row in table.rows)
        if (RegExp(r'^Week (\d+),').firstMatch(row.semanticsLabel ?? '')
            case final RegExpMatch week)
          int.parse(week.group(1)!): (
            int.parse(
              RegExp(
                r', (\d+) (?:kilometre|mile)s?(?:,|$)',
              ).firstMatch(row.semanticsLabel!)!.group(1)!,
            ),
            int.parse(
              RegExp(
                    r'long run (\d+) ',
                  ).firstMatch(row.semanticsLabel!)?.group(1) ??
                  '0',
            ),
          ),
  };

  /// The number beside [label] where the finished plan is first shown.
  int factOf(WidgetTester tester, String label) {
    final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
    return tester
        .widgetList<Text>(
          find.descendant(of: row.first, matching: find.byType(Text)),
        )
        .map((t) => RegExp(r'^(\d+) (?:km|mi)$').firstMatch(t.data ?? ''))
        .nonNulls
        .map((m) => int.parse(m.group(1)!))
        .single;
  }

  for (final (String name, StoredPlan plan) in <(String, StoredPlan)>[
    ('12 weeks', planOf(12)),
    ('24 weeks', planOf(24)),
    ('few days', fewDays),
    ('105 weeks', planOf(105)),
    ('a rhythm', rhythm),
  ]) {
    for (final unit in UnitSystem.values) {
      testWidgets('$name in ${unit.distanceSuffix}: the block, the line and '
          'the preview say what the calendar adds up to', (tester) async {
        final weeks = <int, TrainingWeek>{2: changed(plan, 2)};

        Future<Map<int, (int, int)>> calendar(
          Map<int, TrainingWeek> stored,
        ) async {
          await show(
            tester,
            PlanCalendarScreen(
              key: UniqueKey(),
              plan: plan,
              weeks: stored,
              now: start,
              unit: unit,
            ),
            size: const Size(393, 24000),
          );
          return <int, (int, int)>{
            for (final drawn in tester.widgetList<WeekCalendar>(
              find.byType(WeekCalendar),
            ))
              drawn.week.skeletonIndex: (
                sumOfDays(drawn).toInt(),
                longOf(drawn),
              ),
          };
        }

        /// The volumes the line on this screen is drawn from.
        Map<int, int> line() => <int, int>{
          for (final w
              in tester
                  .widget<PlanVolumeLine>(find.byType(PlanVolumeLine))
                  .weeks)
            w.index: Distance.meters(
              w.volumeMeters,
            ).inDisplayUnit(unit).round(),
        };
        Map<int, int> volumes(Map<int, (int, int)> rows) => <int, int>{
          for (final MapEntry(:key, :value) in rows.entries) key: value.$1,
        };

        Future<void> unfold() async {
          final all = find.textContaining('Show all');
          if (all.evaluate().isEmpty) return;
          await tester.tap(all);
          await tester.pumpAndSettle();
        }

        final drawn = await calendar(weeks);
        await show(
          tester,
          PlanBlockScreen(plan: plan, weeks: weeks, now: start, unit: unit),
          size: const Size(420, 8000),
        );
        await unfold();
        expect(rowsOf(tester), drawn);
        expect(line(), volumes(drawn));
        if (plan != rhythm) {
          final all = volumes(drawn).values.reduce((a, b) => a + b);
          expect(
            find.textContaining('weeks, $all ${unit.distanceSuffix} in all'),
            findsOneWidget,
          );
          final peak = volumes(drawn).values.reduce((a, b) => a > b ? a : b);
          expect(
            find.textContaining('Peaks at $peak ${unit.distanceSuffix}'),
            findsOneWidget,
          );
        }

        await show(
          tester,
          PlanScreen(plan: plan, weeks: weeks, now: start, unit: unit),
          size: const Size(420, 1400),
        );
        expect(line(), volumes(drawn));

        // Before it is accepted nothing of it is stored.
        final before = await calendar(const <int, TrainingWeek>{});
        await show(
          tester,
          PlanArcScreen(
            skeleton: plan.skeleton,
            profile: plan.profile,
            startDate: plan.startDate,
            unit: unit,
          ),
          size: const Size(420, 8000),
        );
        await unfold();
        expect(rowsOf(tester), before);
        expect(line(), volumes(before));

        await show(
          tester,
          PlanRevealScreen(
            build: () async => plan,
            onDone: (_) {},
            unit: unit,
            now: () => start,
          ),
        );
        int most(int Function((int, int)) of) =>
            before.values.map(of).reduce((a, b) => a > b ? a : b);
        if (shapeOf(plan.profile).progresses) {
          expect(factOf(tester, 'Biggest week'), most((w) => w.$1));
          expect(factOf(tester, 'Longest run'), most((w) => w.$2));
        } else {
          expect(find.text('Biggest week'), findsNothing);
        }
      });
    }
  }

  group('race week', () {
    final plan = planOf(12);
    final slot = plan.skeleton.weeks.last;
    final week = draftWeekFor(plan, slot);
    final today = addDays(start, 11 * 7 + 2);

    for (final unit in UnitSystem.values) {
      testWidgets('is the same training in ${unit.distanceSuffix} on the tab, '
          'the calendar and the block', (tester) async {
        await show(
          tester,
          PlanCalendarScreen(
            plan: plan,
            weeks: <int, TrainingWeek>{12: week},
            now: today,
            unit: unit,
          ),
        );
        final far = sumOfDays(
          tester
              .widgetList<WeekCalendar>(find.byType(WeekCalendar))
              .firstWhere((w) => w.raceWeekday != null),
        ).toStringAsFixed(0);

        await show(
          tester,
          PlanScreen(
            plan: plan,
            weeks: <int, TrainingWeek>{12: week},
            now: today,
            unit: unit,
            runs: <RunSummary>[
              RunSummary(
                startedAt: addDays(start, 11 * 7),
                duration: const Duration(minutes: 30),
                distanceMeters: 5000,
                avgPaceSecondsPerKm: 360,
              ),
            ],
          ),
          size: const Size(420, 1400),
        );
        final total = find.textContaining('Total before the race');
        expect(total, findsOneWidget);
        Finder onRowOf(Finder label, String text) => find.byWidgetPredicate(
          (w) =>
              w is Text &&
              w.data == text &&
              (tester.getCenter(find.byWidget(w)).dy -
                          tester.getCenter(label).dy)
                      .abs() <
                  // Half a row: its second line is off the middle of it.
                  16,
        );
        expect(onRowOf(total, far), findsOneWidget);
        // The race keeps its own row and figure.
        expect(find.text(unit.isMetric ? '21.1' : '13.1'), findsOneWidget);

        await show(
          tester,
          PlanBlockScreen(
            plan: plan,
            weeks: <int, TrainingWeek>{12: week},
            now: today,
            unit: unit,
          ),
          size: const Size(420, 2400),
        );
        final row = find.textContaining('Race week');
        expect(onRowOf(row, far), findsOneWidget);
      });
    }

    testWidgets('a race already run is not in what was run before it', (
      tester,
    ) async {
      RunSummary run(int day, double meters) => RunSummary(
        startedAt: addDays(start, 11 * 7 + day),
        duration: const Duration(hours: 1),
        distanceMeters: meters,
        avgPaceSecondsPerKm: 360,
      );
      await show(
        tester,
        PlanScreen(
          plan: plan,
          weeks: <int, TrainingWeek>{12: week},
          now: addDays(start, 11 * 7 + 6),
          runs: <RunSummary>[run(1, 9900), run(6, 21200)],
        ),
        size: const Size(420, 1400),
      );
      expect(find.text('9.9'), findsNWidgets(2));
      expect(find.text('21.2'), findsOneWidget);
      expect(find.text('31.1'), findsNothing);
    });
  });

  testWidgets('a rhythm is given no last week and no total', (tester) async {
    await show(tester, PlanBlockScreen(plan: rhythm, now: addDays(start, 9)));
    expect(find.textContaining('in all'), findsNothing);
    expect(find.textContaining('Weeks 1 to'), findsNothing);
    expect(find.text('Dates'), findsOneWidget);
  });

  testWidgets('a plan that is over has no week drawn as still to come', (
    tester,
  ) async {
    // Its race a week after its last one, as plans were before 2.0.0.
    final whole = planOf(12);
    final short = StoredPlan(
      id: 'short',
      profile: whole.profile,
      skeleton: PlanSkeleton(weeks: whole.skeleton.weeks.take(11).toList()),
      startDate: start,
    );
    Color? inkOf(String text) =>
        tester.widget<Text>(find.text(text).first).style?.color;

    await show(
      tester,
      PlanBlockScreen(plan: short, now: addDays(start, 11 * 7 + 1)),
      size: const Size(420, 2400),
    );
    expect(short.hasEndedBy(addDays(start, 11 * 7 + 1)), isTrue);
    expect(inkOf('7 to 13 Dec'), AppColors.textLabel);
    expect(inkOf('15 to 21 Feb'), AppColors.textLabel);

    // And one not begun has none drawn as past.
    await show(
      tester,
      PlanBlockScreen(key: UniqueKey(), plan: whole, now: addDays(start, -3)),
      size: const Size(420, 2400),
    );
    expect(inkOf('7 to 13 Dec'), AppColors.textPrimary);
  });

  testWidgets('a heading is read as one, and what is under it is not', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(
      tester,
      PlanBlockScreen(plan: planOf(105), now: addDays(start, 9)),
    );
    final heading = tester.getSemantics(find.text('Base weeks'));
    expect(heading.label, 'Base weeks');
    expect(heading.flagsCollection.isHeader, isTrue);
    final paragraph = tester.getSemantics(
      find.textContaining('Easy running at the distance'),
    );
    expect(paragraph.flagsCollection.isHeader, isFalse);
    handle.dispose();
  });

  for (final double width in <double>[320, 393]) {
    // It was an unlabelled arrow in the top corner, over the title. Sent back
    // from the board on 29 December: it read as refresh, in the place the eye
    // lands first, and it is the one thing here that replaces the plan.
    testWidgets('"Start a new plan" is said in words at the foot, at '
        '${width.toInt()}', (tester) async {
      var pressed = 0;
      var opened = 0;
      await show(
        tester,
        PlanScreen(
          plan: planOf(12),
          weeks: const <int, TrainingWeek>{},
          now: addDays(start, 9),
          onReplacePlan: () => pressed++,
          onOpenBlock: () => opened++,
        ),
        size: Size(width, 852),
      );
      expect(find.byType(AppIconButton), findsNothing);
      final Finder words = find.text('Start a new plan');
      await tester.ensureVisible(words);
      await tester.pump();
      final Rect title = tester.getRect(find.text('Half marathon'));
      final Rect button = tester.getRect(
        find.ancestor(of: words, matching: find.byType(AppTextButton)),
      );
      expect(button.height, greaterThanOrEqualTo(44));
      expect(button.top, greaterThan(title.bottom), reason: 'under the plan');
      await tester.tap(words);
      await tester.pump();
      expect(pressed, 1);
      expect(opened, 0);
    });
  }

  for (final (String name, Widget page) in <(String, Widget)>[
    (
      'race week',
      PlanScreen(
        plan: planOf(12),
        weeks: const <int, TrainingWeek>{},
        now: addDays(start, 11 * 7 + 2),
      ),
    ),
    ('base weeks', PlanBlockScreen(plan: planOf(105), now: addDays(start, 9))),
  ]) {
    testWidgets('the heading over $name is on one line at 320', (tester) async {
      await show(tester, page, size: const Size(320, 640));
      final heading = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) =>
                w is Text &&
                RegExp(r'(Race week$)|(^Weeks 1 to)').hasMatch(w.data ?? ''),
          ),
          matching: find.byType(RichText),
        ),
      );
      expect(heading.size.height, lessThan(24));
    });
  }
}
