import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/plan_mappers.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';

/// A runner who goes out once or twice a week can be given a week.
///
/// The longest run of two is at least half of them, and of one it is all of
/// it, so a rule that the long run is at most 40% of the week refused every
/// week such a runner could be set: the coach's, twice, and the app's own.
/// Found on the first plan built on a phone for 2.0.0: no race, twice a week,
/// 5 km a week.
void main() {
  final monday = DateTime(2026, 12, 28);
  const everyDay = <int>{1, 2, 3, 4, 5, 6, 7};

  RunnerProfile keepingFit(int days, {double weekly = 5000}) => RunnerProfile(
    currentWeeklyMeters: weekly,
    longestRecentMeters: 5000,
    daysPerWeek: days,
    availableWeekdays: everyDay,
  );

  RunnerProfile racing(int days) => RunnerProfile(
    goalDistanceMeters: 10000,
    eventDate: DateTime(2027, 3, 21),
    currentWeeklyMeters: 12000,
    longestRecentMeters: 7000,
    daysPerWeek: days,
    availableWeekdays: everyDay,
  );

  TrainingWeek twoRuns(
    SkeletonWeek slot,
    double first,
    double second, {
    int on = DateTime.wednesday,
    int and = DateTime.sunday,
  }) => TrainingWeek(
    skeletonIndex: slot.index,
    sessions: <PlannedSession>[
      PlannedSession(
        weekday: on,
        kind: SessionKind.easy,
        distanceMeters: first,
      ),
      PlannedSession(
        weekday: and,
        kind: SessionKind.easy,
        distanceMeters: second,
      ),
    ],
  );

  for (final days in <int>[1, 2]) {
    test('the app\'s own week for $days a week passes its own check', () {
      for (final profile in <RunnerProfile>[keepingFit(days), racing(days)]) {
        final rules = PlanRules.forShape(shapeOf(profile));
        final skeleton = buildSkeleton(profile, now: monday);
        expect(
          validateSkeleton(skeleton, profile, rules: rules).violations,
          isEmpty,
          reason: '${shapeOf(profile).name}, the outline',
        );
        // Not the last week of a race plan, which is the race's own.
        for (final slot in skeleton.weeks.take(skeleton.weeks.length - 1)) {
          final week = buildFallbackWeek(slot, profile);
          expect(week.runs, hasLength(days));
          expect(
            validateWeek(week, slot, profile, rules: rules).violations,
            isEmpty,
            reason: '${shapeOf(profile).name}, week ${slot.index}',
          );
        }
      }
    });
  }

  test('two runs a week may be shared evenly or 60 to 40, and no further', () {
    final profile = keepingFit(2);
    final rules = PlanRules.forShape(shapeOf(profile));
    final slot = buildSkeleton(profile, now: monday).weeks.first;

    for (final (first, second) in <(double, double)>[
      (2500, 2500),
      (2000, 3000),
      (3000, 2000),
    ]) {
      expect(
        validateWeek(
          twoRuns(slot, first, second),
          slot,
          profile,
          rules: rules,
        ).violations,
        isEmpty,
        reason: '$first and $second',
      );
    }
    // One long run and a token one is still not a week of two runs.
    expect(
      validateWeek(
        twoRuns(slot, 4000, 1000),
        slot,
        profile,
        rules: rules,
      ).has('long_run_fraction'),
      isTrue,
    );
  });

  test('an outline that gives two runs a third of the week is refused', () {
    // What the coach draws from its instructions, which were written for three
    // runs or more. No week of two runs can have a long run that short, so
    // every week of such an outline was refused later, where nothing could be
    // done about it. Refused here it is asked for again.
    final twice = racing(2);
    final drawnForThree = buildSkeleton(racing(3), now: monday);
    final result = validateSkeleton(
      drawnForThree,
      twice,
      rules: PlanRules.forShape(shapeOf(twice)),
    );
    expect(result.has('long_run_too_short'), isTrue);
    expect(
      validateSkeleton(
        drawnForThree,
        racing(3),
        rules: PlanRules.forShape(shapeOf(twice)),
      ).has('long_run_too_short'),
      isFalse,
    );
  });

  test('the coach is told the share for one or two runs, and no one else', () {
    expect(longRunShareToJson(keepingFit(1)), <String, dynamic>{
      'long_run_share': 1.0,
    });
    expect(longRunShareToJson(keepingFit(2)), <String, dynamic>{
      'long_run_share': 0.58,
    });
    // Builds in the stores never send it, and are answered as they were.
    expect(longRunShareToJson(keepingFit(3, weekly: 15000)), isEmpty);
  });

  test('three runs a week are held to what they were', () {
    final profile = keepingFit(3, weekly: 15000);
    final rules = PlanRules.forShape(shapeOf(profile));
    final slot = buildSkeleton(profile, now: monday).weeks.first;
    final week = TrainingWeek(
      skeletonIndex: slot.index,
      sessions: const <PlannedSession>[
        PlannedSession(
          weekday: DateTime.tuesday,
          kind: SessionKind.easy,
          distanceMeters: 4000,
        ),
        PlannedSession(
          weekday: DateTime.thursday,
          kind: SessionKind.easy,
          distanceMeters: 4000,
        ),
        PlannedSession(
          weekday: DateTime.sunday,
          kind: SessionKind.long,
          distanceMeters: 7000,
        ),
      ],
    );
    expect(
      validateWeek(week, slot, profile, rules: rules).has('long_run_fraction'),
      isTrue,
    );
  });

  test('two runs a week are not on days next to each other', () {
    // Monday and Sunday are six days apart inside a week and one day apart
    // across two of them: run, run, then five days off.
    final profile = keepingFit(2);
    final slot = buildSkeleton(profile, now: monday).weeks.first;
    final days = <int>[
      for (final s in buildFallbackWeek(slot, profile).runs) s.weekday,
    ]..sort();
    expect(days, hasLength(2));
    final inside = days.last - days.first;
    final across = 7 - inside;
    expect(inside, greaterThanOrEqualTo(3), reason: '$days');
    expect(across, greaterThanOrEqualTo(3), reason: '$days');
  });
}
