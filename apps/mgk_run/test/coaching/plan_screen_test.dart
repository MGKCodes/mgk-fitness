import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_coach_line.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_brief_sheet.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

void main() {
  // A Saturday, so "today" sits mid-week and the week's Monday is the 20th.
  final now = DateTime(2026, 7, 25);

  final profile = RunnerProfile(
    goalDistanceMeters: 42195,
    eventDate: DateTime(2026, 11, 1),
    currentWeeklyMeters: 40000,
    longestRecentMeters: 18000,
    daysPerWeek: 5,
    availableWeekdays: const <int>{1, 2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: const Duration(minutes: 22),
  );
  final skeleton = buildSkeleton(profile, now: now);

  final plan = StoredPlan(
    id: 'test-plan',
    profile: profile,
    skeleton: skeleton,
    startDate: mondayOf(now),
  );

  /// The two weeks inside the planning horizon, filled from the skeleton.
  final weeks = <int, TrainingWeek>{
    1: buildFallbackWeek(skeleton.weeks[0], profile),
    2: buildFallbackWeek(skeleton.weeks[1], profile),
  };

  final week1 = weeks[1]!;

  Future<void> pumpCoach(
    WidgetTester tester, {
    void Function(SkeletonWeek slot, int weekday)? onOpenWeek,
    void Function(String question)? onPutToCoach,
    List<RunSummary> runs = const <RunSummary>[],
    UnitSystem unit = UnitSystem.metric,
    TrainingPaces? paces,
    VoidCallback? onOpenCalendar,
    VoidCallback? onOpenBlock,
    SessionStatus? Function(int weekday)? statusFor,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: PlanScreen(
          onOpenCalendar: onOpenCalendar,
          onOpenBlock: onOpenBlock,
          plan: plan,
          weeks: weeks,
          now: now,
          statusFor: statusFor,
          onOpenWeek: onOpenWeek,
          onPutToCoach: onPutToCoach,
          runs: runs,
          unit: unit,
          paces: paces,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'with no plan, only a runner who has the coach is told to ask it',
    (tester) async {
      Future<void> show({required bool subscribed}) => tester.pumpWidget(
        MaterialApp(
          home: PlanScreen(subscribed: subscribed, onBuildPlan: () {}),
        ),
      );
      await show(subscribed: true);
      await tester.pumpAndSettle();
      expect(find.textContaining('ask the coach about them'), findsOneWidget);

      await show(subscribed: false);
      await tester.pumpAndSettle();
      expect(find.textContaining('ask the coach'), findsNothing);
      expect(
        find.textContaining('Plans and the coach come with the subscription.'),
        findsOneWidget,
      );
      expect(find.text('Build a plan'), findsOneWidget);
    },
  );

  // The bug this suite exists for: the calendar handed the tapped weekday to
  // its caller and the caller threw it away with `(_)`, so seven cells were one
  // button. Nothing failed — the week still opened — which is exactly why it
  // survived. It stays covered here now that a row *is* the day.
  testWidgets('a day row opens the coach on that session', (tester) async {
    // A 48px grid cell was too small to mean anything on its own, so the whole
    // pane opened the calendar. A full-width row is unambiguous, so it opens
    // the session brief — and the calendar gets its own control in the header.
    var openedCalendar = 0;
    await pumpCoach(tester, onOpenCalendar: () => openedCalendar++);

    await tester.tap(find.text('Thu 23')); // a session day this week
    await tester.pumpAndSettle();

    expect(find.text('How it should feel'), findsOneWidget);
    expect(find.text('Why it is here'), findsOneWidget);
    expect(openedCalendar, 0);
  });

  // The number was never the instruction. A runner chasing 4:39 on an easy day
  // is running their easy days too hard, which is how a block stalls.
  testWidgets('the week says the effort; the pace is one tap away', (
    tester,
  ) async {
    await pumpCoach(tester, paces: pacesFor(profile));

    expect(find.textContaining('target'), findsNothing);
    expect(find.textContaining('/km'), findsNothing);
    // Said of today, which is the one being run.
    expect(find.text('conversational the whole way'), findsOneWidget);

    await tester.tap(find.text('Thu 23'));
    await tester.pumpAndSettle();

    // And behind the tap, a band rather than a number to miss.
    expect(find.textContaining(RegExp(r'\d:\d\d to \d:\d\d')), findsWidgets);
  });

  testWidgets('a rest day is explained, not left blank', (tester) async {
    await pumpCoach(tester);

    // Friday is not an available day for this profile.
    await tester.tap(find.text('Fri 24'));
    await tester.pumpAndSettle();

    expect(find.text('Rest'), findsWidgets);
    expect(find.text('Why it is here'), findsOneWidget);
  });

  testWidgets('the header opens the whole calendar', (tester) async {
    var openedCalendar = 0;
    await pumpCoach(tester, onOpenCalendar: () => openedCalendar++);

    await tester.tap(find.text('Calendar'));
    await tester.pump();

    expect(openedCalendar, 1);
  });

  // Dates, not an index. "W1" is the plan's internal numbering, and a runner
  // cannot match it against a calendar or a race entry.
  testWidgets('the week is headed by its dates and totalled under its days', (
    tester,
  ) async {
    await pumpCoach(tester);

    final heading = find.textContaining('20 to 26 July');
    expect(heading, findsOneWidget);
    final total = find.textContaining(RegExp('^Total'));
    expect(total, findsOneWidget);
    expect(
      tester.getRect(total).top,
      greaterThan(tester.getRect(find.text('Sun 26')).bottom),
    );
  });

  RunSummary run(int day, double meters) => RunSummary(
    id: '$day-$meters',
    startedAt: DateTime(2026, 7, day, 7),
    duration: const Duration(minutes: 40),
    distanceMeters: meters,
    avgPaceSecondsPerKm: 340,
  );

  testWidgets('what was run stands on the row of what was planned', (
    tester,
  ) async {
    // Two runs on the Monday are one day's running. Tuesday was missed.
    await pumpCoach(tester, runs: [run(20, 5120), run(20, 3030)]);

    final ran = find.text('8.2'); // 8.15 km
    // On Monday's row, and in the total beneath it.
    expect(ran, findsNWidgets(2));
    expect(
      tester.getCenter(ran.first).dy,
      closeTo(tester.getCenter(find.text('Mon 20')).dy, 6),
    );
    // A missed day has a dash, and a day still to come has nothing.
    final dash = find.text('–');
    expect(
      tester.widgetList(dash).length,
      week1.runs.where((s) => s.weekday > 1 && s.weekday < 6).length,
    );
  });

  // It was blank under days marked as not run, which read as a figure that
  // had not loaded. From the board, 29 December.
  testWidgets('with runs gone by and none logged, the total says so', (
    tester,
  ) async {
    await pumpCoach(tester);
    final Rect total = tester.getRect(find.textContaining(RegExp('^Total')));
    final Iterable<Rect> dashes = tester
        .widgetList<Text>(find.text('–'))
        .map((t) => tester.getRect(find.byWidget(t)));
    expect(
      dashes.where((d) => (d.center.dy - total.center.dy).abs() < 6),
      hasLength(1),
    );
  });

  // The way to change the week was under the coach's line, below the tab bar
  // on an ordinary phone, and starting a new plan was an arrow in the top
  // corner. From the board, 29 December.
  testWidgets('under the week: change it, then the coach, then a new plan', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: PlanScreen(
          plan: plan,
          weeks: weeks,
          now: now,
          onAdjustWeek: () {},
          onOpenCalendar: () {},
          onPutToCoach: (_) {},
          onReplacePlan: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    double top(Finder what) => tester.getRect(what).top;
    final double total = top(find.textContaining(RegExp('^Total')));
    final double adjust = top(find.text('Adjust this week'));
    final double coach = top(find.byType(PlanCoachLine));
    final double fresh = top(find.text('Start a new plan'));
    expect(adjust, greaterThan(total));
    expect(coach, greaterThan(adjust));
    expect(fresh, greaterThan(coach));
    // Beside it, not under it.
    expect(
      tester.getCenter(find.text('Calendar')).dy,
      closeTo(tester.getCenter(find.text('Adjust this week')).dy, 8),
    );
  });

  testWidgets('today\'s line gives its pace a unit', (tester) async {
    await pumpCoach(tester);
    expect(
      find.textContaining(RegExp(r'\d:\d\d(?! /km)\s*$')),
      findsNothing,
      reason: 'a pace that ends the line without saying per what',
    );
  });

  testWidgets('both columns are in the runner\'s own unit', (tester) async {
    await pumpCoach(
      tester,
      runs: [run(20, 8046.72)],
      unit: UnitSystem.imperial,
    );
    expect(find.text('5.0'), findsNWidgets(2));
    expect(find.textContaining('Total mi'), findsOneWidget);
    expect(find.textContaining('km'), findsNothing);
  });

  testWidgets('the coach\'s line hands over a question and nothing else', (
    tester,
  ) async {
    final asked = <String>[];
    await pumpCoach(tester, onPutToCoach: asked.add);

    await tester.tap(find.byType(CoachBar));
    await tester.pump();

    expect(asked, hasLength(1));
    expect(asked.single, endsWith('?'));
  });

  testWidgets('and with no coach there is no line', (tester) async {
    await pumpCoach(tester);
    expect(find.byType(CoachBar), findsNothing);
  });

  // A status recorded against this week must survive the trip through the
  // week block into the calendar — the marks themselves are covered in
  // week_calendar_test.dart.
  testWidgets('a recorded status reaches the calendar', (tester) async {
    await pumpCoach(
      tester,
      statusFor: (weekday) => switch (weekday) {
        1 => SessionStatus.completed,
        2 => SessionStatus.skipped,
        _ => null,
      },
    );

    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  // Two things claiming to be the plan is one too many. The card headed "The
  // whole block" sat under the week at card weight, so the screen read as a
  // week *and* a plan rather than a week that is part of one.
  testWidgets('the block has no section competing with the week', (
    tester,
  ) async {
    await pumpCoach(tester, onOpenBlock: () {});

    expect(find.text('THE WHOLE BLOCK'), findsNothing);
    expect(find.textContaining('then tapers'), findsNothing);
  });

  // But it is still reachable, from the line that raises the question.
  testWidgets('the goal is the way into the whole block', (tester) async {
    var opened = 0;
    await pumpCoach(tester, onOpenBlock: () => opened++);

    // The position line, "Sunday 1 November. Week 1 of N.", is what a runner is
    // reading at the moment they wonder about the other N-1.
    await tester.tap(find.textContaining('Week 1 of'));
    await tester.pump();

    expect(opened, 1);
  });

  // Naming, on the screen that motivated it: the week says what the runner is
  // doing, and never when — a planned Tuesday has no hour to report.
  testWidgets('the week names activities and dates none of them', (
    tester,
  ) async {
    await pumpCoach(tester);

    expect(find.text('Long run'), findsWidgets);
    expect(find.text('Easy run'), findsWidgets);
    for (final word in <String>['Morning', 'Afternoon', 'Evening']) {
      expect(
        find.textContaining(word),
        findsNothing,
        reason: 'no planned day of the week knows what time it happens',
      );
    }
  });

  // It once put the hour on the clock in front of today's session, over the
  // plain name Today gives the same one.
  testWidgets("today's brief names the session as Today does, with no hour", (
    tester,
  ) async {
    await pumpCoach(tester);

    await tester.tap(find.text('Sat 25'));
    await tester.pumpAndSettle();
    expect(find.byType(SessionBriefSheet), findsOneWidget);
    for (final word in <String>['Morning', 'Afternoon', 'Evening']) {
      expect(find.textContaining(word), findsNothing);
    }
  });

  testWidgets('nor has a brief opened on any other day', (tester) async {
    await pumpCoach(tester);

    await tester.tap(find.text('Thu 23'));
    await tester.pumpAndSettle();
    for (final word in <String>['Morning', 'Afternoon', 'Evening']) {
      expect(find.textContaining(word), findsNothing);
    }
  });

  testWidgets('next week carries no status — nothing has happened yet', (
    tester,
  ) async {
    // statusFor answers for the *current* week, so next week's Monday must not
    // borrow this week's tick.
    await pumpCoach(
      tester,
      statusFor: (w) => w == 1 ? SessionStatus.completed : null,
    );

    expect(find.byIcon(Icons.check), findsOneWidget);
  });
}
