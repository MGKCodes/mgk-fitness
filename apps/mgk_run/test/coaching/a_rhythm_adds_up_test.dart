import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_brief.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup_answers.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_headline.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/prescribed_distance.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

/// What a rhythm says a week of it comes to is what its days add up to.
void main() {
  final start = DateTime(2026, 12, 7); // a Monday

  StoredPlan planOf(RunnerProfile profile) => StoredPlan(
    id: 'rhythm',
    profile: profile,
    skeleton: buildSkeleton(profile, now: start),
    startDate: start,
  );

  RunnerProfile rhythm(
    List<PlanCommitment> commitments, {
    double weekly = 30000,
    int days = 4,
    Set<int> available = const <int>{2, 4, 6, 7},
  }) => RunnerProfile(
    currentWeeklyMeters: weekly,
    longestRecentMeters: 12000,
    daysPerWeek: days,
    availableWeekdays: available,
    commitments: commitments,
  );

  const parkrun = PlanCommitment(
    weekday: DateTime.saturday,
    label: 'parkrun',
    distanceMeters: 5000,
    timed: true,
  );
  const parkrunNoDistance = PlanCommitment(
    weekday: DateTime.saturday,
    label: 'parkrun',
    timed: true,
  );
  const club = PlanCommitment(weekday: DateTime.tuesday, label: 'club night');
  const longClub = PlanCommitment(
    weekday: DateTime.tuesday,
    label: 'club night',
    distanceMeters: 21000,
  );
  const sundayRun = PlanCommitment(
    weekday: DateTime.sunday,
    label: 'long one',
    distanceMeters: 16000,
  );

  final holds = <String, RunnerProfile>{
    'none': rhythm(const <PlanCommitment>[]),
    'one with a distance': rhythm(const <PlanCommitment>[parkrun]),
    'one with none': rhythm(const <PlanCommitment>[parkrunNoDistance]),
    'one of each': rhythm(const <PlanCommitment>[parkrun, club]),
    'two with none': rhythm(const <PlanCommitment>[parkrunNoDistance, club]),
    'no other day': rhythm(
      const <PlanCommitment>[parkrunNoDistance, club],
      weekly: 13000,
      days: 2,
    ),
    'a week that is not whole': rhythm(const <PlanCommitment>[
      parkrunNoDistance,
    ], weekly: 27400),
  };

  /// Whose own distances come to more than they said they run.
  final over = rhythm(const <PlanCommitment>[longClub, sundayRun]);

  String sumOf(TrainingWeek week, UnitSystem unit) =>
      formatPrescribedTotal(week.runs.map((s) => s.distanceMeters), unit);

  for (final MapEntry(key: name, value: profile) in holds.entries) {
    test('commitments: $name. The days add up to what the runner runs', () {
      final plan = planOf(profile);
      final slot = plan.skeleton.weeks.first;
      final week = draftWeekFor(plan, slot);
      expect(week.runs, hasLength(profile.daysPerWeek));
      expect(
        week.volumeMeters,
        closeTo(profile.currentWeeklyMeters, 500),
        reason: '${week.runs.map((s) => s.distanceMeters)}',
      );
      for (final c in profile.commitments) {
        if (c.distanceMeters case final double stated) {
          expect(week.runOn(c.weekday)!.distanceMeters, stated);
        }
      }
      final volumeFaults = validateWeek(
        week,
        slot,
        profile,
        rules: PlanRules.forShape(PlanShape.rhythm),
      ).violations.where((v) => v.code == 'week_volume');
      expect(volumeFaults, isEmpty);
    });
  }

  for (final MapEntry(key: name, value: profile) in <String, RunnerProfile>{
    ...holds,
    'more than the week': over,
  }.entries) {
    for (final unit in UnitSystem.values) {
      test('commitments: $name, in ${unit.distanceSuffix}. The sentence says '
          'the sum of the days', () {
        final plan = planOf(profile);
        final week = draftWeekFor(plan, plan.skeleton.weeks.first);
        expect(
          planOutlook(plan, unit: unit).caption,
          contains('at about ${sumOf(week, unit)}.'),
        );
      });
    }
  }

  group('a rhythm saved before its days added up', () {
    final plan = planOf(rhythm(const <PlanCommitment>[parkrunNoDistance]));

    // What the builder wrote: a share on top of the whole week.
    TrainingWeek old(int index) => TrainingWeek(
      skeletonIndex: index,
      sessions: const <PlannedSession>[
        PlannedSession(
          weekday: 2,
          kind: SessionKind.easy,
          distanceMeters: 12000,
        ),
        PlannedSession(
          weekday: 4,
          kind: SessionKind.easy,
          distanceMeters: 10000,
        ),
        PlannedSession(
          weekday: 6,
          kind: SessionKind.timeTrial,
          distanceMeters: 10000,
          label: 'parkrun',
        ),
        PlannedSession(
          weekday: 7,
          kind: SessionKind.recovery,
          distanceMeters: 8000,
        ),
      ],
    );

    for (final unit in UnitSystem.values) {
      test('says what it holds once every week is such a week, in '
          '${unit.distanceSuffix}', () {
        final weeks = <int, TrainingWeek>{
          for (var i = 1; i <= 12; i++) i: old(i),
        };
        expect(
          planOutlook(plan, weeks: weeks, unit: unit).caption,
          contains('at about ${sumOf(old(1), unit)}.'),
        );
      });

      test('says what most of its weeks are until then, in '
          '${unit.distanceSuffix}', () {
        final fresh = draftWeekFor(plan, plan.skeleton.weeks.last);
        expect(
          planOutlook(
            plan,
            weeks: <int, TrainingWeek>{1: old(1), 2: old(2)},
            unit: unit,
          ).caption,
          contains('at about ${sumOf(fresh, unit)}.'),
        );
      });
    }

    test('and the coach is told the week the runner is looking at', () {
      final said = CoachBrief.write(
        now: start,
        recentRuns: const <RunSummary>[],
        plan: plan,
        week: old(1),
      ).text;
      expect(said, contains('about 40 km a week'));
      expect(
        weekAnswer(
          number: 1,
          plan: plan,
          runs: const <RunSummary>[],
          today: start,
          sessions: old(1),
        ),
        contains('of about 40 km.'),
      );
    });
  });
}
