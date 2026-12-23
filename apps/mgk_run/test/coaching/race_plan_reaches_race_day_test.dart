import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/adaptation_service.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_mappers.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_service.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/goal_draft.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/week_progress.dart';

/// F6: a race plan's last week is the week of the race (ADR-0052).
///
/// The builder counted weeks from today and the plan started on the coming
/// Monday, so a plan built on a Monday, or on a later weekday than the race's,
/// ended the week before the race and race day showed a long run.
RunnerProfile racing(DateTime race, {double goal = 42195}) => RunnerProfile(
  goalDistanceMeters: goal,
  eventDate: race,
  currentWeeklyMeters: 40000,
  longestRecentMeters: 18000,
  daysPerWeek: 5,
  availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
);

/// Offers [skeleton] every time, and keeps what it was told was wrong.
class _SkeletonClient implements PlanClient {
  _SkeletonClient(this.skeleton);

  final PlanSkeleton skeleton;
  final List<List<String>> told = <List<String>>[];

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async {
    told.add(violations);
    return skeleton;
  }

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async => null;

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async => null;
}

/// Answers an adjustment with the same week and one easy run a kilometre
/// shorter.
class _ShortenClient extends _SkeletonClient {
  _ShortenClient(super.skeleton);

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async {
    final at = week.sessions.indexWhere((s) => s.kind == SessionKind.easy);
    return TrainingWeek(
      skeletonIndex: week.skeletonIndex,
      sessions: <PlannedSession>[
        for (final (i, s) in week.sessions.indexed)
          i == at
              ? PlannedSession(
                  weekday: s.weekday,
                  kind: s.kind,
                  distanceMeters: s.distanceMeters - 1000,
                )
              : s,
      ],
    );
  }
}

void main() {
  test('the plan the fault was reported on holds its race', () async {
    // Built Mon 28 Dec 2026 for Sun 28 Mar 2027. It had 12 weeks and ended on
    // 21 March. The race is also the day the clocks change.
    final race = DateTime(2027, 3, 28);
    final plan = await PlanRepository(
      store: InMemoryPlanStore(),
      now: () => DateTime(2026, 12, 28, 9),
    ).create(racing(race));

    expect(plan.startDate, DateTime(2026, 12, 28));
    expect(plan.skeleton.weeks, hasLength(13));
    expect(raceWeekdayIn(plan, plan.skeleton.weeks.last), DateTime.sunday);
  });

  // Every pair of weekdays, in winter and in summer, near and far. The clock is
  // late in the evening, when an elapsed count is a day short.
  for (final (name, firstMonday) in <(String, DateTime)>[
    ('December', DateTime(2026, 12, 7)),
    ('June', DateTime(2027, 6, 7)),
  ]) {
    test('all 49 weekday pairs from $name end in race week', () async {
      for (var built = 0; built < 7; built++) {
        final now = addDays(firstMonday, built).add(const Duration(hours: 22));
        for (var on = 0; on < 7; on++) {
          for (final weeksOff in <int>[7, 13, 20]) {
            final race = addDays(firstMonday, weeksOff * 7 + on);
            final why = 'built $now, race $race';
            final repo = PlanRepository(
              store: InMemoryPlanStore(),
              now: () => now,
            );
            final plan = await repo.create(racing(race));
            final last = plan.skeleton.weeks.last;

            expect(plan.weekIndexOn(race), last.index, reason: why);
            expect(raceWeekdayIn(plan, last), race.weekday, reason: why);
            expect(raceDayIn(plan, last)!.distanceMeters, 42195, reason: why);
            expect(plan.hasEndedBy(race), isFalse, reason: why);
            expect(
              plan.hasEndedBy(addDays(race, 7)),
              isTrue,
              reason: 'no week after the race: $why',
            );
            // Nothing else is asked for on the day, nor a long run before it.
            final week = await repo.weekFor(plan, last);
            expect(week.sessionOn(race.weekday), isNull, reason: why);
            expect(
              isRaceWeekShaped(week, raceWeekday: race.weekday),
              isTrue,
              reason: why,
            );
          }
        }
      }
    });
  }

  group('at the six-week edge', () {
    // Three bands, by days from the start Monday. Under 35 nothing builds. From
    // 35 to 41 the screens refuse it and the builder still can, because a goal
    // offered on a Monday and confirmed on the Tuesday loses a week. From 42 the
    // screens accept it.
    test(
      'what the check accepts builds, and one week nearer still does',
      () async {
        for (var built = 0; built < 7; built++) {
          final now = addDays(DateTime(2026, 9, 7), built);
          final start = comingMondayFrom(now);
          // From well inside to well outside, a day at a time.
          for (var days = 28; days <= 49; days++) {
            final race = addDays(start, days);
            final why = 'built $now, race $race';
            final accepted = !raceTooCloseToPlan(race, now);
            expect(accepted, days >= 42, reason: why);
            expect(
              GoalDraft(
                goalDistanceMeters: 10000,
                eventDate: race,
              ).isValid(now),
              accepted,
              reason: why,
            );

            final repo = PlanRepository(
              store: InMemoryPlanStore(),
              now: () => now,
            );
            if (days >= 35) {
              final plan = await repo.create(racing(race, goal: 10000));
              expect(plan.weekIndexOn(race), plan.skeleton.weeks.length);
              expect(
                raceWeekdayIn(plan, plan.skeleton.weeks.last),
                race.weekday,
              );
            } else {
              await expectLater(
                repo.create(racing(race, goal: 10000)),
                throwsA(
                  isA<PlanRejectedException>()
                      .having(
                        (e) => e.has('race_day_outside_final_week'),
                        'refused for the race',
                        isTrue,
                      )
                      .having(
                        (e) => e.has('plan_length'),
                        'as a wrong length',
                        isFalse,
                      ),
                ),
                reason: why,
              );
            }
          }
        }
      },
    );
  });

  group('the validator', () {
    final start = DateTime(2026, 12, 28);
    final profile = racing(DateTime(2027, 3, 28)); // week 13

    ValidationResult of(int weeks) => validateSkeleton(
      buildSkeleton(profile, now: start, weeks: weeks),
      profile,
      startDate: start,
    );

    test('takes only the plan whose last week holds the race', () {
      expect(of(13).isValid, isTrue, reason: '${of(13).violations}');
      for (final weeks in <int>[11, 12, 14, 15]) {
        final result = of(weeks);
        expect(result.has('race_day_outside_final_week'), isTrue);
        expect(result.has('plan_length'), isTrue, reason: '$weeks weeks');
        expect(
          result.violations.last.message,
          contains('exactly 13 weeks'),
          reason: 'what the model is told to fix',
        );
      }
    });
  });

  group('a plan the model lays out', () {
    final now = DateTime(2026, 12, 28, 9);
    final profile = racing(DateTime(2027, 3, 28));

    test('is held to the same count, and told it', () async {
      // What the model has always been asked for: a week a week from today.
      final client = _SkeletonClient(
        buildSkeleton(profile, now: now, weeks: 12),
      );
      final plan = await PlanRepository(
        store: InMemoryPlanStore(),
        generator: PlanService(client: client, now: () => now),
        now: () => now,
      ).create(profile);

      expect(client.told, hasLength(2));
      expect(client.told.last.join(), contains('exactly 13 weeks'));
      expect(plan.skeleton.weeks, hasLength(13), reason: 'built in Dart');
    });

    test('is kept when it reaches the race', () async {
      final client = _SkeletonClient(
        buildSkeleton(profile, now: now, weeks: 13),
      );
      final result = await PlanService(
        client: client,
        now: () => now,
      ).generateSkeleton(profile);
      expect(result.source, PlanSource.model);
    });

    test('is asked for by its length, for a race and nothing else', () {
      expect(planLengthToJson(profile, comingMondayFrom(now)), {
        'plan_start_date': '2026-12-28',
        'plan_weeks': 13,
      });
      expect(
        planLengthToJson(profile.copyWith(clearEventDate: true), now),
        isEmpty,
      );
    });
  });

  // Built and saved by an earlier version: 12 weeks, ending 21 March, for a race
  // on 28 March. It stays as it is, and it goes on working.
  group('a plan already saved that ends the week before its race', () {
    final race = DateTime(2027, 3, 28);
    final profile = racing(race);
    late AppDatabase db;
    late DriftPlanStore store;
    late StoredPlan plan;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      store = DriftPlanStore(db);
      await store.savePlan(
        StoredPlan(
          id: 'short',
          profile: profile,
          skeleton: buildSkeleton(
            profile,
            now: DateTime(2026, 12, 28),
            weeks: 12,
          ),
          startDate: DateTime(2026, 12, 28),
        ),
      );
      plan = (await store.loadActivePlan())!;
    });
    tearDown(() => db.close());

    /// The coach's adjustment, wired as Home wires it.
    Future<AdaptationProposal?> adjust(DateTime now) async {
      final repo = PlanRepository(store: store, now: () => now);
      final slot = plan.weekOn(now);
      final week = await repo.weekFor(plan, slot);
      final monday = plan.dateFor(weekIndex: slot.index, weekday: 1, on: now);
      final proposal =
          await AdaptationService(
            client: _ShortenClient(plan.skeleton),
          ).propose(
            week: week,
            slot: slot,
            profile: plan.profile,
            request: 'make Tuesday shorter',
            weekStart: monday,
            now: now,
            soFar: weekAsRun(
              week: week,
              weekStart: monday,
              now: now,
              runs: const [],
              since: plan.startDate,
            ),
          );
      if (proposal != null) await repo.saveRevisedWeek(plan, proposal.week);
      return proposal;
    }

    test('loads with the weeks it was saved with', () {
      expect(plan.skeleton.weeks, hasLength(12));
    });

    test('can be adjusted in any week, the last one included', () async {
      for (var week = 0; week < 12; week++) {
        final now = addDays(plan.startDate, week * 7);
        final proposal = await adjust(now);
        expect(proposal, isNotNull, reason: 'week ${week + 1}');
        final stored = await store.loadWeek(plan, week + 1);
        expect(stored!.volumeMeters, proposal!.week.volumeMeters);
      }
    });

    test('still announces the race, on the week and on the day', () async {
      // The Plan tab stays on week 12, and Home reads the race off its date.
      for (var day = 22; day <= 28; day++) {
        final now = DateTime(2027, 3, day, 8);
        final today = await PlanRepository(
          store: store,
          now: () => now,
        ).today(plan);
        expect(today.slot.index, 12);
        expect(raceDayIn(plan, today.slot), isNull);
        expect(today.race!.daysAway, 28 - day);
      }
      final onTheDay = await PlanRepository(
        store: store,
        now: () => DateTime(2027, 3, 28, 8),
      ).today(plan);
      expect(onTheDay.race!.headline, 'Race day');
      expect(onTheDay.session!.kind, SessionKind.long);
    });

    test('and a new plan for the same race takes its place whole', () async {
      final fresh = await PlanRepository(
        store: store,
        now: () => DateTime(2027, 1, 13),
      ).create(profile);
      expect(fresh.weekIndexOn(race), fresh.skeleton.weeks.length);
    });
  });
}
