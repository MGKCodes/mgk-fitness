import 'package:flutter/material.dart' show SizedBox, TextField;
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';

import 'support/plan_setup.dart';

/// The summary at the end of setup. It took the place of a long form
/// (ADR-0056), and these are that form's tests, asked of it.
void main() {
  final now = DateTime(2026, 7, 25);
  final future = DateTime(2026, 11, 1);

  IntakeSlots complete() => IntakeSlots(
    goalDistanceMeters: 42000,
    eventDate: future,
    currentWeeklyMeters: 40000,
    longestRecentMeters: 18000,
    daysPerWeek: 5,
    availableWeekdays: const <int>{1, 2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: const Duration(minutes: 22),
  );

  Future<List<RunnerProfile>> pump(
    WidgetTester tester,
    IntakeSlots slots,
  ) async {
    final built = <RunnerProfile>[];
    await pumpSummary(tester, slots, now: now, built: built);
    return built;
  }

  bool canBuild(WidgetTester tester) =>
      pill(tester, 'Build my plan').onPressed != null;

  testWidgets('a complete set of answers is listed and can be built', (
    tester,
  ) async {
    await pump(tester, complete());

    expect(find.text('42 km'), findsOneWidget);
    expect(find.text('Sun 1 Nov 2026'), findsOneWidget);
    expect(find.text('40 km'), findsOneWidget);
    expect(find.text('18 km'), findsOneWidget);
    expect(find.text('5 a week: Mon, Tue, Thu, Sat, Sun'), findsOneWidget);
    expect(find.text('5K in 22:00'), findsOneWidget);
    expect(canBuild(tester), isTrue);
  });

  testWidgets('building hands over the metric profile', (tester) async {
    final built = await pump(tester, complete());

    await tester.tap(find.text('Build my plan'));
    await tester.pump();

    expect(built.single.goalDistanceMeters, 42000);
    expect(built.single.eventDate, future);
    expect(built.single.currentWeeklyMeters, 40000);
    expect(built.single.longestRecentMeters, 18000);
    expect(built.single.daysPerWeek, 5);
    expect(built.single.availableWeekdays, <int>{1, 2, 4, 6, 7});
    expect(built.single.timeTrialDistanceMeters, 5000);
    expect(built.single.timeTrialDuration, const Duration(minutes: 22));
  });

  testWidgets('what is missing is marked, and nothing is built without it', (
    tester,
  ) async {
    await pump(
      tester,
      const IntakeSlots(goalDistanceMeters: 42000, daysPerWeek: 5),
    ); // missing volume, longest, time trial

    expect(find.text('Still needed'), findsNWidgets(3));
    expect(find.text('Fill in what is still needed first.'), findsOneWidget);
    expect(canBuild(tester), isFalse);
  });

  testWidgets('an answer changed to something implausible cannot be saved, '
      'and one heard so cannot be built', (tester) async {
    final controller = await pumpSummary(tester, complete(), now: now);
    expect(canBuild(tester), isTrue);

    // 2 km a week is below the plausible floor. The Dart check that guards the
    // conversation guards the sheet.
    await tester.tap(find.text('Weekly distance now'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('A plan needs at least 5 km a week'),
      findsOneWidget,
    );
    expect(pill(tester, 'Save').onPressed, isNull);
    expect(controller.slots.currentWeeklyMeters, 40000);
    await tester.pumpWidget(const SizedBox());

    await pump(
      tester,
      complete().merge(const IntakeSlots(currentWeeklyMeters: 2000)),
    );
    expect(
      find.textContaining('A plan needs at least 5 km a week'),
      findsOneWidget,
    );
    expect(find.text('Put right the line marked above first.'), findsOneWidget);
    expect(canBuild(tester), isFalse);
  });

  // ---- shapes other than a block -------------------------------------------
  //
  // ADR-0011 gave plans four shapes, but the form was written for one. It
  // rebuilt IntakeSlots from its own fields (dropping shape and commitments)
  // and force-unwrapped goal and event date, so "Build my plan" threw
  // "Unexpected null value" for a rhythm or a horizon. Found by walking
  // onboarding against the live coach, which is the only way it could be.

  IntakeSlots rhythm() => const IntakeSlots(
    shape: PlanShape.rhythm,
    commitments: <PlanCommitment>[
      PlanCommitment(
        weekday: DateTime.saturday,
        distanceMeters: 5000,
        label: 'parkrun',
        timed: true,
      ),
    ],
    currentWeeklyMeters: 20000,
    longestRecentMeters: 8000,
    daysPerWeek: 3,
    availableWeekdays: <int>{2, 4, 6},
  );

  IntakeSlots horizon() => const IntakeSlots(
    shape: PlanShape.horizon,
    goalDistanceMeters: 42195,
    currentWeeklyMeters: 25000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: <int>{1, 3, 5, 7},
    // A horizon `progresses`, so the validator wants a time trial to derive
    // pace bands from — unlike a rhythm, which is not blocked on being
    // assessed. Omitting it here leaves the button correctly disabled.
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: Duration(minutes: 26),
  );

  testWidgets('a rhythm is built without a goal or a date', (tester) async {
    final built = await pump(tester, rhythm());

    await tester.tap(find.text('Build my plan'));
    await tester.pump();

    expect(built, hasLength(1), reason: 'tapping used to throw');
    expect(built.single.goalDistanceMeters, isNull);
    expect(built.single.eventDate, isNull);
    // The substance of the rhythm has to survive the screen it is checked on.
    expect(built.single.commitments, hasLength(1));
    expect(built.single.commitments.single.label, 'parkrun');
    expect(built.single.commitments.single.weekday, DateTime.saturday);
    expect(built.single.commitments.single.timed, isTrue);
  });

  testWidgets('a rhythm is never asked when their race is', (tester) async {
    await pump(tester, rhythm());

    // The question ADR-0011 exists to stop, and the one the intake prompt goes
    // out of its way never to ask.
    expect(find.text('Race day'), findsNothing);
    // Nor for a goal distance they said they do not have.
    expect(find.text('Goal'), findsNothing);
    expect(find.text('Still needed'), findsNothing);
    // What they DO have is shown back to them, in their own word for it.
    expect(find.text('parkrun, Saturdays, 5 km, timed'), findsOneWidget);
  });

  testWidgets('a horizon keeps its goal and is asked for no date', (
    tester,
  ) async {
    final built = await pump(tester, horizon());

    // A distance to reach, with no race entered: that is the distinction.
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('Marathon'), findsOneWidget);
    expect(find.text('Race day'), findsNothing);

    await tester.tap(find.text('Build my plan'));
    await tester.pump();

    expect(built, hasLength(1), reason: 'tapping used to throw');
    // Not exactly 42195: a plan is built from distances to a tenth of a
    // kilometre, so the goal is 42200. Within `raceName`'s 50 m tolerance, so
    // it is still called a Marathon.
    expect(built.single.goalDistanceMeters, closeTo(42195, 50));
    expect(built.single.eventDate, isNull);
  });

  testWidgets('a block still gets both, unchanged', (tester) async {
    await pump(tester, complete());

    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('Race day'), findsOneWidget);
  });
}
