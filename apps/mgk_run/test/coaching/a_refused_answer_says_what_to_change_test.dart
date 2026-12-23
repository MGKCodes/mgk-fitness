import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_answers.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'support/plan_setup.dart';

/// An answer a plan cannot be built from is refused in a sentence that says
/// what to change. It used to be the check's own words: "Weekly volume (2 km)
/// is outside a plausible range."
void main() {
  final now = DateTime(2026, 10, 20, 9);

  IntakeSlots runs(double? meters, {int weekday = 2}) => IntakeSlots(
    commitments: <PlanCommitment>[
      PlanCommitment(weekday: weekday, label: 'Club', distanceMeters: meters),
    ],
  );

  /// Every way each answer can be refused.
  final faults =
      <(String, PlanAnswer, IntakeSlots, {String km, String? miles})>[
        (
          'a race that has been',
          PlanAnswer.race,
          IntakeSlots(eventDate: DateTime(2026, 10, 1)),
          km: 'Race day has to be after today. Pick a later date.',
          miles: null,
        ),
        (
          'too little a week',
          PlanAnswer.weekly,
          const IntakeSlots(currentWeeklyMeters: 2000),
          km:
              'A plan needs at least 5 km a week to build on. Check the '
              'figure, or come back when you are running that much.',
          miles:
              'A plan needs at least 3.2 mi a week to build on. Check the '
              'figure, or come back when you are running that much.',
        ),
        (
          'too much a week',
          PlanAnswer.weekly,
          const IntakeSlots(currentWeeklyMeters: 400000),
          km: 'That is more than 250 km a week. Check the figure.',
          miles: 'That is more than 155.3 mi a week. Check the figure.',
        ),
        (
          'a longest run of nothing',
          PlanAnswer.longest,
          const IntakeSlots(longestRecentMeters: 0),
          km: 'Give the distance of a run you have done.',
          miles: null,
        ),
        (
          'a longest run too long',
          PlanAnswer.longest,
          const IntakeSlots(longestRecentMeters: 90000),
          km: 'That is more than 80 km in one run. Check the figure.',
          miles: 'That is more than 49.7 mi in one run. Check the figure.',
        ),
        (
          'a longest run over the week',
          PlanAnswer.longest,
          const IntakeSlots(
            currentWeeklyMeters: 18000,
            longestRecentMeters: 21000,
          ),
          km:
              'That is further than the 18 km you run in a week. Change this '
              'or your weekly distance.',
          miles:
              'That is further than the 11.2 mi you run in a week. Change '
              'this or your weekly distance.',
        ),
        (
          'more days than there are',
          PlanAnswer.days,
          const IntakeSlots(daysPerWeek: 9),
          km: 'Pick from 1 to 7 days a week.',
          miles: null,
        ),
        (
          'fewer days than runs',
          PlanAnswer.days,
          const IntakeSlots(daysPerWeek: 5, availableWeekdays: <int>{2, 4}),
          km:
              'That is fewer days than the 5 runs a week you chose. Pick more '
              'days or fewer runs.',
          miles: null,
        ),
        (
          'a race of no time',
          PlanAnswer.recentRace,
          const IntakeSlots(
            timeTrialDistanceMeters: 5000,
            timeTrialDuration: Duration.zero,
          ),
          km: 'The distance and the time both have to be more than zero.',
          miles: null,
        ),
        (
          'a race faster than anybody',
          PlanAnswer.recentRace,
          const IntakeSlots(
            timeTrialDistanceMeters: 5000,
            timeTrialDuration: Duration(minutes: 5),
          ),
          km:
              'That comes to 1:00 /km, which is too fast to set your paces '
              'from. Check the distance and the time.',
          miles:
              'That comes to 1:37 /mi, which is too fast to set your paces '
              'from. Check the distance and the time.',
        ),
        (
          'a race slower than a walk',
          PlanAnswer.recentRace,
          const IntakeSlots(
            timeTrialDistanceMeters: 5000,
            timeTrialDuration: Duration(minutes: 75),
          ),
          km:
              'That comes to 15:00 /km, which is too slow to set your paces '
              'from. Check the distance and the time.',
          miles: null,
        ),
        (
          'a goal too short',
          PlanAnswer.goal,
          const IntakeSlots(goalDistanceMeters: 400),
          km: 'Pick a goal from 1 km to 200 km.',
          miles: 'Pick a goal from 0.7 mi to 124.2 mi.',
        ),
        (
          'a goal too long',
          PlanAnswer.goal,
          const IntakeSlots(goalDistanceMeters: 400000),
          km: 'Pick a goal from 1 km to 200 km.',
          miles: null,
        ),
        (
          'a weekly run on no day',
          PlanAnswer.routine,
          runs(5000, weekday: 0),
          km: 'Pick a day for each run you do every week.',
          miles: null,
        ),
        (
          'a weekly run too long',
          PlanAnswer.routine,
          runs(300000),
          km:
              'A run you do every week can be up to 200 km. Change its '
              'distance.',
          miles:
              'A run you do every week can be up to 124.2 mi. Change its '
              'distance.',
        ),
      ];

  for (final (String name, PlanAnswer answer, IntakeSlots slots, :km, :miles)
      in faults) {
    test('$name is said in a sentence, in the runner\'s own unit', () {
      expect(slots.sanityIssues(now), isNotEmpty, reason: 'it is refused');
      expect(answerProblem(answer, slots, now, unit: UnitSystem.metric), km);
      if (miles != null) {
        expect(
          answerProblem(answer, slots, now, unit: UnitSystem.imperial),
          miles,
        );
      }
    });
  }

  test('no refusal is in the words of the check, and none has a dash', () {
    for (final (_, PlanAnswer answer, IntakeSlots slots, km: _, miles: _)
        in faults) {
      for (final unit in UnitSystem.values) {
        final said = answerProblem(answer, slots, now, unit: unit)!;
        expect(said, isNot(kUnexplainedAnswer));
        expect(said, isNot(matches('plausible|exceeds|volume|commitment|—')));
        if (!unit.isMetric) expect(said, isNot(contains('km')));
        for (final issue in slots.sanityIssues(now)) {
          expect(said.toLowerCase(), isNot(contains(issue.message)));
        }
      }
    }
  });

  test('a limit that is quoted is one that is taken', () {
    double typed(double figure, UnitSystem unit) =>
        figure * (unit.isMetric ? metersPerKilometer : metersPerMile);
    for (final (UnitSystem unit, double week, double goal, double top)
        in const <(UnitSystem, double, double, double)>[
          (UnitSystem.metric, 5, 1, 200),
          (UnitSystem.imperial, 3.2, 0.7, 124.2),
        ]) {
      expect(
        IntakeSlots(currentWeeklyMeters: typed(week, unit)).sanityIssues(now),
        isEmpty,
      );
      for (final double far in <double>[goal, top]) {
        expect(
          IntakeSlots(goalDistanceMeters: typed(far, unit)).sanityIssues(now),
          isEmpty,
        );
      }
    }
  });

  // --- the button at the end ---

  testWidgets('"Runs only, no plan" is not offered a plan', (tester) async {
    final built = <RunnerProfile>[];
    await pumpSummary(
      tester,
      const IntakeSlots(shape: PlanShape.log),
      now: now,
      built: built,
    );
    expect(find.text('Build my plan'), findsNothing);
    await tester.tap(find.widgetWithText(PillButton, 'Start without a plan'));
    await tester.pump();
    expect(built.single.goalDistanceMeters, isNull);
    expect(built.single.commitments, isEmpty);
  });
}
