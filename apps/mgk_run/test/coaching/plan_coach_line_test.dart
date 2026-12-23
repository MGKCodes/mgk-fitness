import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_coach_line.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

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
    expect(lineOn(thursday), 'Sunday is your longest run so far.');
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
}
