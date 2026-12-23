import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_calendar.dart';

/// The calendar opens on the week today is in (F11, and screen board P4).
///
/// It used to jump to "(week - 1) × 208pt" and then correct itself onto this
/// week's pane if that pane had been built. Weeks are not 208pt tall, so the
/// further in the runner was, and the larger their text, the further off the
/// jump landed, until this week was never built and nothing corrected it.
void main() {
  final start = DateTime(2026, 9, 7); // a Monday

  /// A plan of exactly [weeks] weeks, ending in the week of its race.
  StoredPlan planOf(int weeks) {
    final profile = RunnerProfile(
      goalDistanceMeters: 21097.5,
      eventDate: addDays(start, weeks * 7 - 1),
      currentWeeklyMeters: 30000,
      longestRecentMeters: 12000,
      daysPerWeek: 4,
      availableWeekdays: const <int>{1, 3, 5, 6},
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: const Duration(minutes: 25),
    );
    final skeleton = buildSkeleton(profile, now: start);
    if (skeleton.weeks.length != weeks) throw StateError('not $weeks weeks');
    return StoredPlan(
      id: 'p',
      profile: profile,
      skeleton: skeleton,
      startDate: start,
    );
  }

  Future<void> open(
    WidgetTester tester, {
    required StoredPlan plan,
    required DateTime today,
    Size size = const Size(393, 852),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: PlanCalendarScreen(
          plan: plan,
          weeks: const <int, TrainingWeek>{},
          now: today,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  final thisWeek = find.byWidgetPredicate(
    (w) => w is WeekCalendar && w.today != null,
  );

  for (final int weeks in <int>[24, 105]) {
    final plan = planOf(weeks);
    for (final Size size in const <Size>[Size(360, 640), Size(393, 852)]) {
      for (final double textScale in <double>[1, 1.5, 2]) {
        for (final int weekIn in <int>[2, weeks ~/ 2, weeks - 4]) {
          testWidgets('week $weekIn of $weeks, ${size.width.round()} wide, '
              'text at $textScale: this week is at the top', (tester) async {
            await open(
              tester,
              plan: plan,
              today: addDays(start, (weekIn - 1) * 7 + 2),
              size: size,
              textScale: textScale,
            );

            expect(thisWeek, findsOneWidget);
            final bar = tester.getBottomLeft(find.byType(AppBar)).dy;
            final top = tester.getTopLeft(thisWeek).dy;
            expect(top, greaterThanOrEqualTo(bar), reason: 'not under the bar');
            // And the week starts at the top rather than somewhere below it.
            expect(top - bar, lessThan(40), reason: '${top - bar} below it');
          });
        }
      }
    }
  }

  testWidgets('the last week is on the screen, whole', (tester) async {
    await open(
      tester,
      plan: planOf(105),
      today: addDays(start, 104 * 7 + 2),
      textScale: 2,
    );
    expect(thisWeek, findsOneWidget);
    final box = tester.getRect(thisWeek);
    expect(box.top, greaterThanOrEqualTo(56));
    expect(box.bottom, lessThanOrEqualTo(852));
  });

  // With one week left there was half a screen of nothing under it, and no
  // sign that there was anything above.
  for (final int weeks in <int>[24, 105]) {
    for (final double textScale in <double>[1, 2]) {
      for (final int left in <int>[0, 1]) {
        testWidgets('$left weeks after this one of $weeks, text at $textScale: '
            'no blank under the plan, and the weeks before it show', (
          tester,
        ) async {
          await open(
            tester,
            plan: planOf(weeks),
            today: addDays(start, (weeks - 1 - left) * 7 + 2),
            textScale: textScale,
          );

          final box = tester.getRect(thisWeek);
          expect(box.top, greaterThan(56), reason: 'whole');
          expect(box.bottom, lessThanOrEqualTo(852));
          final last = tester.getRect(find.byType(WeekCalendar).last).bottom;
          expect(last, greaterThan(852 - 60), reason: 'at the foot');
          final earlier = tester
              .widgetList<WeekCalendar>(find.byType(WeekCalendar))
              .where(
                (w) => w.weekStart.isBefore(
                  addDays(start, (weeks - 1 - left) * 7),
                ),
              );
          expect(earlier, isNotEmpty);
          expect(
            tester.getRect(find.byWidget(earlier.last)).bottom,
            greaterThan(56),
          );
          // Nothing further down to go, and the top still reached.
          final position = tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position;
          expect(position.pixels, position.maxScrollExtent);
          await tester.fling(
            find.byType(Scrollable),
            const Offset(0, 20000),
            20000,
          );
          await tester.pumpAndSettle();
          position.jumpTo(position.minScrollExtent);
          await tester.pumpAndSettle();
          position.jumpTo(position.minScrollExtent);
          await tester.pumpAndSettle();
          expect(
            tester
                .widgetList<WeekCalendar>(find.byType(WeekCalendar))
                .map((w) => w.weekStart),
            contains(start),
          );
        });
      }
    }
  }

  testWidgets('a plan shorter than the screen starts at the top of it', (
    tester,
  ) async {
    await open(
      tester,
      plan: planOf(6),
      today: addDays(start, 5 * 7 + 2),
      size: const Size(393, 1400),
    );
    final weeks = find
        .byType(WeekCalendar)
        .evaluate()
        .map((e) => tester.getTopLeft(find.byWidget(e.widget)).dy);
    expect(weeks, hasLength(6));
    expect(weeks.reduce((a, b) => a < b ? a : b), lessThan(56 + 40));
  });

  testWidgets('the weeks already run are above, in order', (tester) async {
    await open(tester, plan: planOf(24), today: addDays(start, 11 * 7 + 2));

    await tester.drag(find.byType(Scrollable), const Offset(0, 400));
    await tester.pumpAndSettle();

    final shown = tester
        .widgetList<WeekCalendar>(find.byType(WeekCalendar))
        .map((w) => w.weekStart)
        .toList();
    final onScreen = <(double, DateTime)>[
      for (final e in find.byType(WeekCalendar).evaluate())
        (
          tester.getTopLeft(find.byWidget(e.widget)).dy,
          (e.widget as WeekCalendar).weekStart,
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    expect(shown.length, greaterThan(2));
    for (var i = 1; i < onScreen.length; i++) {
      expect(onScreen[i].$2, addDays(onScreen[i - 1].$2, 7));
    }
    // And the first one is as far up as it goes.
    await tester.fling(find.byType(Scrollable), const Offset(0, 6000), 9000);
    await tester.pumpAndSettle();
    final first = tester
        .widgetList<WeekCalendar>(find.byType(WeekCalendar))
        .map((w) => w.weekStart)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    expect(first, start);
  });
}
