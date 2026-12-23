import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_coach_line.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

/// What the coach's line on Plan says is worked out from the plan and the log,
/// so every one of them has to be true of both.
void main() {
  final start = DateTime(2026, 12, 7);
  final race = DateTime(2027, 2, 28);
  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: race,
    currentWeeklyMeters: 30000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
  );
  final plan = StoredPlan(
    id: 'line',
    profile: profile,
    skeleton: buildSkeleton(profile, now: start, weeks: 12),
    startDate: start,
  );

  RunSummary run(DateTime at, double meters) => RunSummary(
    id: '$at',
    startedAt: at,
    duration: const Duration(hours: 1),
    distanceMeters: meters,
    avgPaceSecondsPerKm: 340,
  );

  String? lineOn(DateTime day, {List<RunSummary> runs = const []}) =>
      planCoachLine(
        plan,
        week: draftWeekFor(plan, plan.weekOn(day)),
        today: day,
        runs: runs,
      )?.line;

  test('a long run is the longest only when nothing on the log is longer', () {
    final thursday = DateTime(2027, 1, 14, 8);
    expect(lineOn(thursday), 'Sunday will be your longest run so far.');
    expect(
      lineOn(thursday, runs: [run(DateTime(2027, 1, 3, 9), 21000)]),
      isNot(contains('longest')),
    );
  });

  test('on race day it is about the race, until there is a run', () {
    final morning = DateTime(2027, 2, 28, 7);
    expect(lineOn(morning), startsWith('Race day.'));
    expect(
      lineOn(
        DateTime(2027, 2, 28, 14),
        runs: [run(DateTime(2027, 2, 28, 9), 21200)],
      ),
      isNull,
    );
  });

  test('and after it there is none', () {
    expect(lineOn(DateTime(2027, 3, 2)), isNull);
  });

  test('every line comes with a question', () {
    for (var day = 0; day < 84; day++) {
      final today = addDays(start, day);
      final says = planCoachLine(
        plan,
        week: draftWeekFor(plan, plan.weekOn(today)),
        today: today,
      );
      expect(says, isNotNull, reason: '$today');
      expect(says!.question, endsWith('?'));
      expect(says.line, isNot(contains('\u2014')));
    }
  });

  group('every sentence, and the plan that says it', () {
    PlannedSession session(int weekday, SessionKind kind, double km) =>
        PlannedSession(weekday: weekday, kind: kind, distanceMeters: km * 1000);

    // Longer than anything a week here asks for, so the long run is not news.
    final longAgo = run(DateTime(2026, 11, 1, 9), 30000);

    StoredPlan of(
      RunnerProfile profile, {
      Phase phase = Phase.build,
      bool deload = false,
      bool easyOnly = false,
      int weeks = 12,
    }) => StoredPlan(
      id: 'of',
      profile: profile,
      startDate: start,
      skeleton: PlanSkeleton(
        weeks: <SkeletonWeek>[
          for (var i = 1; i <= weeks; i++)
            SkeletonWeek(
              index: i,
              phase: phase,
              volumeMeters: 30000,
              longRunMeters: 10000,
              isDeload: deload,
              easyOnly: easyOnly,
            ),
        ],
      ),
    );
    const undated = RunnerProfile(
      goalDistanceMeters: 21097.5,
      currentWeeklyMeters: 30000,
      longestRecentMeters: 12000,
      daysPerWeek: 4,
      availableWeekdays: <int>{2, 4, 6, 7},
    );
    const rhythm = RunnerProfile(
      currentWeeklyMeters: 30000,
      longestRecentMeters: 12000,
      daysPerWeek: 4,
      availableWeekdays: <int>{2, 4, 6, 7},
    );

    // Week 6: Monday 11 to Sunday 17 January.
    final two = <PlannedSession>[
      session(2, SessionKind.interval, 8),
      session(4, SessionKind.threshold, 8),
      session(7, SessionKind.long, 14),
    ];
    final one = <PlannedSession>[
      session(2, SessionKind.easy, 8),
      session(4, SessionKind.threshold, 8),
      session(7, SessionKind.long, 14),
    ];
    DateTime january(int day) => DateTime(2027, 1, day, 20);

    String? says(
      DateTime today, {
      StoredPlan? on,
      List<PlannedSession>? week,
      List<RunSummary>? runs,
      UnitSystem unit = UnitSystem.metric,
    }) => planCoachLine(
      on ?? plan,
      week: TrainingWeek(skeletonIndex: 6, sessions: week ?? one),
      today: today,
      runs: runs ?? <RunSummary>[longAgo],
      unit: unit,
    )?.line;

    test('nothing while the week is being read', () {
      for (var day = 11; day <= 17; day++) {
        expect(planCoachLine(plan, week: null, today: january(day)), isNull);
      }
    });

    test('before the plan starts', () {
      expect(
        says(DateTime(2026, 12, 1)),
        'Your plan asks nothing of you until Monday 7 Dec.',
      );
    });

    test('a plan that ended before its race', () {
      expect(
        says(DateTime(2027, 2, 24), on: of(profile, weeks: 11)),
        'The training is done. What is left is the race.',
      );
    });

    test('a rhythm', () {
      expect(
        says(january(13), on: of(rhythm)),
        'The same shape every week, for as long as you want it.',
      );
    });

    test('race day, and race week', () {
      expect(says(race), 'Race day. Start slower than feels right.');
      expect(
        says(DateTime(2027, 2, 24)),
        'Race week. Less running, so that you start fresh.',
      );
    });

    test('a taper, with a race and without one', () {
      expect(
        says(january(13), on: of(profile, phase: Phase.taper)),
        'Less running from here, so that you start the race fresh.',
      );
      expect(
        says(january(13), on: of(undated, phase: Phase.taper)),
        'Less running from here. The build is behind you.',
      );
    });

    test('and nothing a plan with no race says is about one', () {
      for (final phase in Phase.values) {
        for (var day = 0; day < 90; day++) {
          final line = says(addDays(start, day), on: of(undated, phase: phase));
          expect(line ?? '', isNot(contains('race')), reason: '$phase $day');
        }
      }
    });

    test('the longest run, before it, on the day and after it', () {
      expect(
        says(january(14), runs: const []),
        'Sunday will be your longest run so far.',
      );
      expect(
        says(january(17), runs: const []),
        'Today is your longest run so far.',
      );
      // 60 metres short of 14 km, which the app counts as done.
      final done = run(DateTime(2027, 1, 17, 9), 13940);
      expect(
        says(january(17), runs: [done]),
        "Today's long run is done, your longest so far. Eat, drink and rest.",
      );
      expect(
        says(january(17), runs: [longAgo, done]),
        "Today's long run is done. Eat, drink and rest.",
      );
      // Further than was asked is done too.
      expect(
        says(january(17), runs: [run(DateTime(2027, 1, 17, 9), 21000)]),
        startsWith("Today's long run is done"),
      );
      // Three kilometres of it is not done, nor is it still to be run.
      expect(
        says(january(17), runs: [run(DateTime(2027, 1, 17, 9), 3000)]),
        'Keep the easy days easy, and the week looks after itself.',
      );
    });

    test('an easier week, and a base week', () {
      expect(
        says(january(13), on: of(profile, deload: true)),
        'An easier week, on purpose. It is where the training settles in.',
      );
      expect(
        says(january(13), on: of(profile, easyOnly: true)),
        'Easy running only, until the build starts.',
      );
    });

    test('one hard day in the week', () {
      expect(
        says(january(13)),
        'Thursday is the hard one. Keep the other days easy.',
      );
      expect(
        says(january(14)),
        'Today is the hard one. Keep the other days easy.',
      );
    });

    test('one hard day left of two', () {
      expect(
        says(january(13), week: two),
        'Thursday is the hard one left. Keep the other days easy.',
      );
      expect(
        says(january(14), week: two),
        'Today is the hard one left. Keep the other days easy.',
      );
    });

    test('a hard day that has been run', () {
      final thursday = run(DateTime(2027, 1, 14, 7), 7900);
      final tuesday = run(DateTime(2027, 1, 12, 7), 8100);
      expect(
        says(january(14), runs: [longAgo, thursday]),
        "Today's hard run is done. Nothing else this week is hard.",
      );
      expect(
        says(january(12), week: two, runs: [longAgo, tuesday]),
        "Today's hard run is done. Keep it easy until Thursday.",
      );
      expect(
        says(
          january(14),
          week: two.take(2).toList(),
          runs: [longAgo, thursday],
        ),
        "Today's hard run is done, and it was the last of the week.",
      );
    });

    test('done is judged in the unit it was asked for in', () {
      // 8 km is asked for as 5 mi. 5 mi less a tenth.
      final short = run(DateTime(2027, 1, 14, 7), 7100);
      expect(
        says(january(14), runs: [longAgo, short], unit: UnitSystem.imperial),
        startsWith("Today's hard run is done"),
      );
    });

    test('neither hard nor long left, or more than one hard day to come', () {
      const line = 'Keep the easy days easy, and the week looks after itself.';
      expect(says(january(15)), line);
      expect(says(january(11), week: two), line);
    });
  });
}
