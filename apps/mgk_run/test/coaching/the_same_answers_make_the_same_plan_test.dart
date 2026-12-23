import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/plan_mappers.dart';
import 'package:mgk_run/src/features/coaching/domain/goal_draft.dart';
import 'package:mgk_run/src/features/coaching/domain/intake_slots.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_flow.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_answers.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'support/old_confirmation_form.dart';
import 'support/plan_setup.dart';

/// Setup asks in one pass and no longer ends in a form (ADR-0056). Nothing about
/// what a plan is built from was meant to change with it, so here the form it
/// replaced, kept as it was, is given the same answers, and what each hands to
/// the builder is compared: the profile, the weeks built from it, and what the
/// validator says of them.
void main() {
  final now = DateTime(2026, 9, 30); // a Wednesday
  final start = comingMondayFrom(now); // Mon 5 Oct

  /// Everything a profile holds, and everything built from it.
  Map<String, Object?> all(RunnerProfile p) {
    final Map<String, Object?> plan;
    if (shapeOf(p).hasWeeks) {
      final PlanSkeleton skeleton = buildSkeleton(p, now: now);
      plan = <String, Object?>{
        'weeks': <Object?>[
          for (final w in skeleton.weeks)
            <String, Object?>{...skeletonWeekToJson(w), 'easy': w.easyOnly},
        ],
        'faults': <String>[
          for (final v in validateSkeleton(
            skeleton,
            p,
            startDate: start,
          ).violations)
            '${v.code}: ${v.message}',
        ],
      };
    } else {
      plan = const <String, Object?>{};
    }
    return <String, Object?>{
      'profile': runnerProfileToJson(p),
      'race': p.eventDate,
      'commitments': encodeCommitments(p.commitments),
      'time trial': p.timeTrialDuration,
      ...plan,
    };
  }

  /// The old flow: the turns merged one over another, then the form, and its
  /// button. Null when the form would not build.
  Future<RunnerProfile?> byTheForm(
    WidgetTester tester,
    IntakeSlots slots, {
    String? first,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(420, 1800);
    addTearDown(tester.view.reset);
    RunnerProfile? built;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ProfileConfirmationScreen(
          key: UniqueKey(),
          slots: slots,
          now: () => now,
          onConfirm: (p) => built = p,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (first != null) {
      expect(find.text(kRaceTooCloseMessage), findsOneWidget);
      expect(find.text('Build my plan'), findsNothing);
      await tester.tap(find.text(first));
      await tester.pumpAndSettle();
    }
    if (find.text('Build my plan').evaluate().isEmpty) return null;
    await tester.tap(find.text('Build my plan'));
    await tester.pump();
    return built;
  }

  /// The whole of the new one, from the shape question to the builder.
  Future<RunnerProfile?> inOnePass(
    WidgetTester tester,
    String shape,
    List<IntakeSlots> turns, {
    String? first,
  }) async {
    RunnerProfile? built;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: CoachFlow(
          key: UniqueKey(),
          coach: ScriptedCoach(<IntakeSlots>[const IntakeSlots(), ...turns]),
          now: () => now,
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          buildPlan: (profile) async {
            built = profile;
            return StoredPlan(
              id: 'p',
              profile: profile,
              skeleton: buildSkeleton(profile, now: now),
              startDate: start,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(shape));
    await tester.pumpAndSettle();
    for (int i = 0; i < turns.length; i++) {
      await tester.enterText(find.byType(TextField), 'Answer $i');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('See the summary'));
    await tester.pumpAndSettle();
    if (first != null) {
      expect(find.text(kRaceTooCloseMessage), findsOneWidget);
      expect(find.text('Build my plan'), findsNothing);
      await tester.tap(find.text(first));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Build my plan'));
    await tester.pumpAndSettle();
    return built;
  }

  /// A runner's answers, a turn at a time, as the model reads them.
  final conversations =
      <
        ({
          String name,
          String shape,
          PlanShape makes,
          List<IntakeSlots> turns,
          String? first,
        })
      >[
        (
          name: 'a race plan',
          shape: 'I have a race coming up',
          makes: PlanShape.block,
          first: null,
          turns: <IntakeSlots>[
            const IntakeSlots(goalDistanceMeters: 21097.5),
            IntakeSlots(eventDate: DateTime(2027, 1, 17)),
            const IntakeSlots(currentWeeklyMeters: 32450),
            const IntakeSlots(longestRecentMeters: 14000),
            const IntakeSlots(
              daysPerWeek: 4,
              availableWeekdays: <int>{2, 4, 6, 7},
            ),
            const IntakeSlots(
              timeTrialDistanceMeters: 5000,
              timeTrialDuration: Duration(minutes: 23, seconds: 41),
              injuryNotes: ' left calf, on hills ',
            ),
          ],
        ),
        (
          name: 'a race far enough off for base weeks',
          shape: 'I have a race coming up',
          makes: PlanShape.block,
          first: null,
          turns: <IntakeSlots>[
            IntakeSlots(
              goalDistanceMeters: 42195,
              eventDate: DateTime(2027, 6, 27),
            ),
            const IntakeSlots(
              currentWeeklyMeters: 40000,
              longestRecentMeters: 18000,
            ),
            const IntakeSlots(daysPerWeek: 5),
            const IntakeSlots(
              timeTrialDistanceMeters: 10000,
              timeTrialDuration: Duration(minutes: 48),
            ),
          ],
        ),
        (
          name: 'a routine, one of its runs with a distance and one without',
          shape: 'I want to keep a routine',
          makes: PlanShape.rhythm,
          first: null,
          turns: <IntakeSlots>[
            const IntakeSlots(
              commitments: <PlanCommitment>[
                PlanCommitment(
                  weekday: DateTime.saturday,
                  label: 'parkrun',
                  distanceMeters: 5000,
                  timed: true,
                ),
                PlanCommitment(weekday: DateTime.tuesday, label: 'run club'),
              ],
            ),
            const IntakeSlots(
              currentWeeklyMeters: 20000,
              longestRecentMeters: 8000,
            ),
            const IntakeSlots(
              daysPerWeek: 3,
              availableWeekdays: <int>{2, 4, 6},
            ),
          ],
        ),
        (
          name: 'a race refused for being too close, then built without it',
          shape: 'I have a race coming up',
          makes: PlanShape.horizon,
          first: 'Build without a race',
          turns: <IntakeSlots>[
            IntakeSlots(
              goalDistanceMeters: 10000,
              eventDate: DateTime(2026, 10, 21),
            ),
            const IntakeSlots(
              currentWeeklyMeters: 30000,
              longestRecentMeters: 12000,
            ),
            const IntakeSlots(
              daysPerWeek: 4,
              availableWeekdays: <int>{1, 3, 5, 6},
            ),
            const IntakeSlots(
              timeTrialDistanceMeters: 5000,
              timeTrialDuration: Duration(minutes: 25),
            ),
          ],
        ),
      ];

  for (final c in conversations) {
    testWidgets('${c.name}: the same plan either way', (tester) async {
      final chosen = switch (c.shape) {
        'I want to keep a routine' => PlanShape.rhythm,
        _ => PlanShape.block,
      };
      final merged = c.turns.fold(
        IntakeSlots(shape: chosen),
        (slots, turn) => slots.merge(turn),
      );
      final old = await byTheForm(tester, merged, first: c.first);
      final fresh = await inOnePass(tester, c.shape, c.turns, first: c.first);

      expect(old, isNotNull);
      expect(fresh, isNotNull);
      expect(all(fresh!), all(old!));
      expect(shapeOf(fresh), c.makes, reason: 'and it is the plan meant');
      expect(all(fresh)['weeks'], isNotEmpty);
    });
  }

  testWidgets('and the same is built, or refused, over a spread of answers', (
    tester,
  ) async {
    final races = <DateTime?>[
      null,
      DateTime(2026, 9, 1), // been
      DateTime(2026, 10, 21), // three weeks
      addDays(now, 42), // too close from the Monday
      addDays(start, 41),
      addDays(start, 42), // the first that is far enough
      DateTime(2027, 3, 7),
      addDays(start, 104 * 7), // the last week a plan reaches
      addDays(start, 120 * 7), // further than that
    ];
    const parkrun = <PlanCommitment>[
      PlanCommitment(weekday: 6, label: 'parkrun', distanceMeters: 5000),
    ];
    int built = 0;
    int refused = 0;
    int sooner = 0;
    for (final PlanShape? shape in <PlanShape?>[null, ...PlanShape.values]) {
      for (final DateTime? race in races) {
        for (final (double? goal, double weekly, int? days, Set<int>? on)
            in <(double?, double, int?, Set<int>?)>[
              (21097.5, 32449, 4, <int>{2, 4, 6, 7}),
              (null, 20000, 3, null),
              (10000, 2000, 3, null), // too little a week
              (10000, 30000, 5, <int>{1, 2}), // too few days
              (42195, 40000, null, null),
            ]) {
          final slots = IntakeSlots(
            shape: shape,
            goalDistanceMeters: goal,
            eventDate: race,
            commitments: shape == PlanShape.rhythm ? parkrun : null,
            currentWeeklyMeters: weekly,
            longestRecentMeters: weekly / 3,
            daysPerWeek: days,
            availableWeekdays: on,
            timeTrialDistanceMeters: 5000,
            timeTrialDuration: const Duration(minutes: 24),
          );
          final old = await byTheForm(tester, slots);
          final why =
              '$shape, race $race, goal $goal, $weekly m, $days days on $on';
          // A distance and a date make a race plan whatever the kind was called
          // (`shapeOf`), and the form did not ask the six-week rule of one that
          // was called a routine or a distance to reach. It lit its button, and
          // the builder refused the plan one screen later, in the same words.
          // That is the one difference: it is refused a screen sooner.
          final faults = old == null
              ? const <Object?>[]
              : all(old)['faults'] as List<Object?>? ?? const <Object?>[];
          bool fault(String code) =>
              faults.any((f) => '$f'.startsWith('$code:'));
          if (old != null &&
              goal != null &&
              fault('race_day_outside_final_week') &&
              !fault('plan_length')) {
            sooner++;
            expect(raceIsTooClose(asBuilt(slots), now), isTrue, reason: why);
            expect(canBuildFrom(slots, now), isFalse, reason: why);
            continue;
          }
          expect(
            canBuildFrom(slots, now),
            old != null,
            reason: '$why, $faults',
          );
          if (old == null) {
            refused++;
            continue;
          }
          built++;
          expect(all(profileFrom(slots)), all(old), reason: why);
        }
      }
    }
    // It would prove nothing if one side of it were empty.
    expect(built, greaterThan(20));
    expect(refused, greaterThan(20));
    expect(sooner, greaterThan(0));
  });
}
