import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_arc_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_steps_table.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_detail_screen.dart';

void main() {
  final now = DateTime(2026, 7, 25);

  RunnerProfile profile() => RunnerProfile(
    goalDistanceMeters: 42195,
    eventDate: DateTime(2026, 11, 1),
    currentWeeklyMeters: 40000,
    longestRecentMeters: 18000,
    daysPerWeek: 5,
    availableWeekdays: const <int>{1, 2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: const Duration(minutes: 22),
  );

  TrainingPaces paces() => TrainingPaces.fromRace(
    Distance.meters(5000),
    const Duration(minutes: 22),
  );

  testWidgets('PlanArcScreen shows the goal, projected time, and every week', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final p = profile();
    final skeleton = buildSkeleton(p, now: now);
    SkeletonWeekTapped? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: PlanArcScreen(
          skeleton: skeleton,
          profile: p,
          startDate: comingMondayFrom(now),
          onOpenWeek: (w) => tapped = SkeletonWeekTapped(w.index),
        ),
      ),
    );

    expect(find.text('Your plan'), findsOneWidget);
    expect(find.text('42 km goal'), findsOneWidget);
    expect(find.textContaining('Projected'), findsOneWidget);
    // A row per week — check the first and last labels exist.
    expect(find.text('Week 1'), findsOneWidget);
    expect(find.text('Week ${skeleton.weeks.length}'), findsOneWidget);
    expect(find.text('Taper'), findsWidgets);

    await tester.tap(find.text('Week 1'));
    await tester.pump();
    expect(tapped?.index, 1);
  });

  testWidgets('WeekDetailScreen shows sessions, paces, rest, and provisional', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final p = profile();
    final slot = buildSkeleton(p, now: now).weeks[5]; // a build week
    final week = buildFallbackWeek(slot, p);

    await tester.pumpWidget(
      MaterialApp(
        home: WeekDetailScreen(week: week, slot: slot, paces: paces()),
      ),
    );

    expect(find.textContaining('Provisional'), findsOneWidget);
    expect(find.text('Long run'), findsOneWidget);
    // An activity, not a zone: the week screen names the thing the runner is
    // doing, and "Threshold" on its own names only how hard it is.
    expect(find.text('Threshold run'), findsOneWidget);
    // Each run says its pace on its own steps, and nowhere as one target.
    expect(find.byType(SessionStepsTable), findsWidgets);
    expect(find.textContaining('target'), findsNothing);
    // Wednesday and Friday aren't in the available set -> rest.
    expect(find.text('Rest'), findsWidgets);
  });

  // The supersede path was implemented and unit-tested but unreachable: with a
  // plan in place the only build-a-plan action lived on the empty state.
  testWidgets('the arc offers a way to start a new plan', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final p = profile();
    var asked = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlanArcScreen(
          skeleton: buildSkeleton(p, now: now),
          profile: p,
          startDate: comingMondayFrom(now),
          onReplacePlan: () => asked++,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Start a new plan'));
    await tester.pump();
    expect(asked, 1);
  });

  testWidgets('with no coach there is no start-a-new-plan action', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final p = profile();
    await tester.pumpWidget(
      MaterialApp(
        home: PlanArcScreen(
          skeleton: buildSkeleton(p, now: now),
          profile: p,
          startDate: comingMondayFrom(now),
        ),
      ),
    );

    expect(find.byTooltip('Start a new plan'), findsNothing);
  });

  // A zero got in from a profile saved with a half-filled time trial, and the
  // prediction divides by it.
  testWidgets('a time trial of zero is no prediction, not a crash', (
    tester,
  ) async {
    for (final (double? meters, Duration? time) in <(double?, Duration?)>[
      (0, const Duration(minutes: 22)),
      (5000, Duration.zero),
      (0, Duration.zero),
      (null, null),
    ]) {
      final p = RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime(2026, 11, 1),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 5,
        availableWeekdays: const <int>{1, 2, 4, 6, 7},
        timeTrialDistanceMeters: meters,
        timeTrialDuration: time,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PlanArcScreen(
            key: ValueKey<Object>((meters, time)),
            skeleton: buildSkeleton(profile(), now: now),
            profile: p,
            startDate: comingMondayFrom(now),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('rojected'), findsNothing);
    }
  });
}

/// Tiny record of a tapped week, to assert onOpenWeek fired.
class SkeletonWeekTapped {
  const SkeletonWeekTapped(this.index);
  final int index;
}
