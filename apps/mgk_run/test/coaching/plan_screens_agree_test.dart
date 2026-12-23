import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/prescribed_distance.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_block_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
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
    testWidgets('all of "Start a new plan" can be pressed at '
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
      final box = tester.getRect(find.byType(AppIconButton));
      expect(box.width, greaterThanOrEqualTo(48));
      expect(box.height, greaterThanOrEqualTo(48));
      for (final at in <Offset>[
        box.topLeft + const Offset(1, 1),
        box.topRight + const Offset(-1, 1),
        box.bottomLeft + const Offset(1, -1),
        box.bottomRight + const Offset(-1, -1),
        box.center,
      ]) {
        await tester.tapAt(at);
        await tester.pump();
      }
      expect(pressed, 5);
      expect(opened, 0);
      expect(
        box.top,
        greaterThanOrEqualTo(0),
        reason: 'and it is on the screen',
      );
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
