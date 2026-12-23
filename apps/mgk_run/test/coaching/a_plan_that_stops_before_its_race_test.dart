import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_block_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_calendar.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_list.dart';

/// Before 2.0.0 a race plan built on a Monday ended the week before its race
/// (F6, ADR-0052). Those plans are left as they were saved, so the screens
/// have to be true about them: the race is not in any week they hold, and in
/// race week itself no day of theirs is today.
void main() {
  final start = DateTime(2026, 12, 28); // a Monday
  final race = DateTime(2027, 3, 28); // the Sunday of what would be week 13

  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: race,
    currentWeeklyMeters: 30000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: const Duration(minutes: 25),
  );
  final plan = StoredPlan(
    id: 'before-2',
    profile: profile,
    skeleton: buildSkeleton(profile, now: start, weeks: 12),
    startDate: start,
  );
  final last = plan.skeleton.weeks.last;
  final weeks = <int, TrainingWeek>{12: buildFallbackWeek(last, profile)};

  final inLastWeek = DateTime(2027, 3, 18);
  final inRaceWeek = DateTime(2027, 3, 25);

  Future<void> pump(WidgetTester tester, Widget screen) async {
    await tester.binding.setSurfaceSize(const Size(393, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark, home: screen));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  final saysWhen = find.textContaining('Race day is Sunday 28 March');

  for (final (String point, DateTime now) in <(String, DateTime)>[
    ('in its last week', inLastWeek),
    ('in race week', inRaceWeek),
  ]) {
    testWidgets('Plan $point says when the race is', (tester) async {
      await pump(tester, PlanScreen(plan: plan, weeks: weeks, now: now));
      expect(find.text('Race day'), findsNothing);
      expect(saysWhen, findsOneWidget);
    });

    testWidgets('the whole block $point says when the race is', (tester) async {
      await pump(tester, PlanBlockScreen(plan: plan, now: now));
      await tester.scrollUntilVisible(saysWhen, 300);
      expect(saysWhen, findsOneWidget);
    });
  }

  testWidgets('in race week no day of the last week is lit as today', (
    tester,
  ) async {
    await pump(tester, PlanScreen(plan: plan, weeks: weeks, now: inRaceWeek));
    expect(tester.widget<WeekList>(find.byType(WeekList)).today, isNull);

    await pump(
      tester,
      PlanCalendarScreen(plan: plan, weeks: weeks, now: inRaceWeek),
    );
    for (final w in tester.widgetList<WeekCalendar>(
      find.byType(WeekCalendar),
    )) {
      expect(w.today, isNull);
      expect(w.title?.toLowerCase(), isNot(contains('this week')));
    }
  });

  testWidgets('and in the last week itself, today is', (tester) async {
    await pump(tester, PlanScreen(plan: plan, weeks: weeks, now: inLastWeek));
    expect(tester.widget<WeekList>(find.byType(WeekList)).today, inLastWeek);
  });
}
