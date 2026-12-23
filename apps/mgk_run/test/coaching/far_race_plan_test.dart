import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_errors.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_backup_rows.dart';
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
import 'package:mgk_run/src/features/coaching/presentation/plan_reveal_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// F7: a race more than 24 weeks off gets easy base weeks, then the 24-week
/// build (ADR-0053). It used to be refused, and the runner was told the race
/// was too close.
RunnerProfile racing(DateTime race, {double weekly = 40000, int days = 5}) =>
    RunnerProfile(
      goalDistanceMeters: 42195,
      eventDate: race,
      currentWeeklyMeters: weekly,
      longestRecentMeters: weekly * 0.45,
      daysPerWeek: days,
      availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
    );

/// Answers every week with [week], and keeps what it was asked for.
class _Client implements PlanClient {
  _Client({this.week, this.refuse});

  final TrainingWeek? Function(SkeletonWeek slot, RunnerProfile profile)? week;
  final Object? refuse;
  int skeletonsAsked = 0;
  final List<List<String>> told = <List<String>>[];

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async {
    skeletonsAsked++;
    if (refuse != null) throw refuse!;
    return null;
  }

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async {
    told.add(violations);
    if (refuse != null) throw refuse!;
    return week?.call(slot, profile);
  }

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async => null;
}

void main() {
  final now = DateTime(2026, 12, 23, 9); // a Wednesday
  final start = DateTime(2026, 12, 28);

  /// A race on the Sunday of week [weeks].
  DateTime raceIn(int weeks) => addDays(start, weeks * 7 - 1);

  Set<SessionKind> kindsIn(TrainingWeek week) => <SessionKind>{
    for (final s in week.sessions) s.kind,
  };

  test('the marathon the fault was reported on builds', () async {
    // It was refused with "week 39 of 24".
    final race = DateTime(2027, 9, 26);
    final plan = await PlanRepository(
      store: InMemoryPlanStore(),
      now: () => now,
    ).create(racing(race));

    expect(plan.skeleton.weeks, hasLength(39));
    expect(plan.weekIndexOn(race), 39);
    expect(raceDayIn(plan, plan.skeleton.weeks.last)!.weekday, DateTime.sunday);
  });

  test('every length up to two years passes every rule', () {
    for (var weeks = 6; weeks <= kMaxPlanWeeks; weeks++) {
      for (final weekly in <double>[8000, 15000, 40000, 90000, 250000]) {
        final profile = racing(raceIn(weeks), weekly: weekly);
        final skeleton = buildSkeleton(profile, now: now);
        expect(skeleton.weeks, hasLength(weeks));
        expect(
          skeleton.weeks.map((w) => w.index),
          List<int>.generate(weeks, (i) => i + 1),
        );
        final result = validateSkeleton(skeleton, profile, startDate: start);
        expect(
          result.isValid,
          isTrue,
          reason: 'weeks=$weeks weekly=$weekly ${result.violations}',
        );
      }
    }
  });

  test('the furthest race the app accepts is one the builder reaches', () {
    // Asked on each weekday, because the start moves and the limit does not.
    for (var day = 0; day < 7; day++) {
      final asked = addDays(now, day);
      final race = addDays(asked, kMaxDaysToRace);
      expect(
        GoalDraft(goalDistanceMeters: 42195, eventDate: race).isValid(asked),
        isTrue,
      );
      final profile = racing(race);
      expect(
        validateSkeleton(
          buildSkeleton(profile, now: asked),
          profile,
          startDate: comingMondayFrom(asked),
        ).isValid,
        isTrue,
      );
    }
  });

  test('the last 24 weeks are the 24-week plan, unchanged', () {
    final build = buildSkeleton(racing(raceIn(24)), now: now).weeks;
    for (final weeks in <int>[25, 26, 39, 60, 105]) {
      final all = buildSkeleton(racing(raceIn(weeks)), now: now).weeks;
      final last = all.sublist(weeks - 24);
      for (var i = 0; i < 24; i++) {
        final why = '$weeks weeks, build week ${i + 1}';
        expect(last[i].phase, build[i].phase, reason: why);
        expect(last[i].volumeMeters, build[i].volumeMeters, reason: why);
        expect(last[i].longRunMeters, build[i].longRunMeters, reason: why);
        expect(last[i].isDeload, build[i].isDeload, reason: why);
        expect(last[i].easyOnly, isFalse, reason: why);
      }
    }
    expect(build.any((w) => w.easyOnly), isFalse);
  });

  test('the base holds what the runner runs, with a down week every four', () {
    for (var weeks = 25; weeks <= kMaxPlanWeeks; weeks++) {
      final all = buildSkeleton(racing(raceIn(weeks)), now: now).weeks;
      final base = all.sublist(0, weeks - 24);
      for (final w in base) {
        expect(w.phase, Phase.base);
        expect(w.easyOnly, isTrue);
        expect(
          w.volumeMeters,
          w.isDeload ? lessThan(40000) : 40000,
          reason: 'never past where the build begins',
        );
      }
      // The build opens with four full weeks, so the base ends on a down one.
      expect(base.last.isDeload, isTrue, reason: '$weeks weeks');
      if (base.length > 1) expect(base.first.isDeload, isFalse);
    }
  });

  test('base weeks are easy running, with steps, and pass as a week', () {
    for (var days = 3; days <= 7; days++) {
      final profile = racing(raceIn(39), days: days).copyWith(
        timeTrialDistanceMeters: 5000,
        timeTrialDuration: const Duration(minutes: 22),
      );
      final weeks = buildSkeleton(profile, now: now).weeks;
      for (final slot in weeks.take(15)) {
        final week = buildFallbackWeek(slot, profile);
        expect(
          kindsIn(week).difference(const <SessionKind>{
            SessionKind.easy,
            SessionKind.recovery,
            SessionKind.long,
          }),
          isEmpty,
          reason: '$days days, week ${slot.index}',
        );
        for (final s in week.runs) {
          expect(s.steps, isNotEmpty);
        }
        final result = validateWeek(
          week,
          slot,
          profile,
          weekStart: addDays(start, (slot.index - 1) * 7),
          now: now,
        );
        expect(result.isValid, isTrue, reason: '${result.violations}');
      }
      // And the build's own first week has its quality session back.
      expect(
        buildFallbackWeek(
          weeks[15],
          profile,
        ).sessions.any((s) => s.kind.isHard),
        days > 2,
      );
    }
  });

  test('a refit of a base week adds nothing hard', () {
    final profile = racing(raceIn(39));
    final slot = buildSkeleton(profile, now: now).weeks[1];
    final week = buildFallbackWeek(slot, profile);
    final monday = addDays(start, 7);
    final refitted = refitWeek(
      week: week,
      slot: slot,
      profile: profile,
      // Wednesday, with Monday and Tuesday missed.
      soFar: weekAsRun(
        week: week,
        weekStart: monday,
        now: addDays(monday, 2),
        runs: const [],
        since: start,
      ),
    );
    expect(refitted.runs, isNotEmpty);
    expect(refitted.sessions.any((s) => s.kind.isHard), isFalse);
  });

  group('the validator, on a base week', () {
    final profile = racing(raceIn(39));
    final slot = buildSkeleton(profile, now: now).weeks.first;

    TrainingWeek withOne(SessionKind kind) {
      final week = buildFallbackWeek(slot, profile);
      return TrainingWeek(
        skeletonIndex: week.skeletonIndex,
        sessions: <PlannedSession>[
          for (final (i, s) in week.sessions.indexed)
            PlannedSession(
              weekday: s.weekday,
              kind: i == 0 ? kind : s.kind,
              distanceMeters: s.distanceMeters,
            ),
        ],
      );
    }

    test('refuses a quality session in a generated one', () {
      for (final kind in <SessionKind>[
        SessionKind.threshold,
        SessionKind.interval,
        SessionKind.timeTrial,
        SessionKind.marathonPace,
      ]) {
        expect(
          validateWeek(
            withOne(kind),
            slot,
            profile,
          ).has('quality_in_base_week'),
          isTrue,
          reason: kind.name,
        );
      }
      expect(
        validateWeek(withOne(SessionKind.easy), slot, profile).isValid,
        isTrue,
      );
    });

    test('allows one the runner asked for', () {
      expect(
        validateWeek(
          withOne(SessionKind.threshold),
          slot,
          profile,
          rules: const PlanRules.adaptation(),
        ).isValid,
        isTrue,
      );
    });
  });

  group('on disk', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('a two-year plan comes back whole, base weeks and all', () async {
      final profile = racing(raceIn(kMaxPlanWeeks));
      final built = await PlanRepository(
        store: DriftPlanStore(db),
        now: () => now,
      ).create(profile);
      final loaded = (await DriftPlanStore(db).loadActivePlan())!;

      expect(loaded.skeleton.weeks, hasLength(kMaxPlanWeeks));
      for (var i = 0; i < kMaxPlanWeeks; i++) {
        final a = built.skeleton.weeks[i];
        final b = loaded.skeleton.weeks[i];
        expect(b.index, a.index);
        expect(b.phase, a.phase);
        expect(b.volumeMeters, a.volumeMeters);
        expect(b.isDeload, a.isDeload);
        expect(b.easyOnly, a.easyOnly, reason: 'week ${a.index}');
      }
      expect(
        validateSkeleton(
          loaded.skeleton,
          loaded.profile,
          startDate: loaded.startDate,
        ).isValid,
        isTrue,
      );
    });

    /// Puts [plan] through the backup's rows and onto an empty phone. The
    /// backup's distances are single precision, so they come back rounded.
    Future<StoredPlan> restored(StoredPlan plan, {TrainingWeek? week}) async {
      double real(Object? v) => Float32List.fromList(<double>[v! as double])[0];
      final row = planRow(plan, 'u');
      final weeks = weekRows(plan, 'u');
      await db.restorePlan(
        plan: PlansCompanion.insert(
          id: row['id'] as String,
          goalDistanceM: Value(real(row['goal_distance_m'])),
          eventDate: Value(DateTime.parse(row['event_date'] as String)),
          startDate: DateTime.parse(row['start_date'] as String),
          weeks: row['weeks'] as int,
          currentWeeklyM: real(row['current_weekly_m']),
          longestRecentM: real(row['longest_recent_m']),
          daysPerWeek: row['days_per_week'] as int,
          availableWeekdays: (row['available_weekdays'] as List).join(','),
        ),
        weeks: <PlanWeeksCompanion>[
          for (final w in weeks)
            PlanWeeksCompanion.insert(
              planId: w['plan_id'] as String,
              weekNumber: w['week_number'] as int,
              phase: w['phase'] as String,
              targetVolumeM: real(w['target_volume_m']),
              longRunM: real(w['long_run_m']),
              isDeload: Value(w['is_deload'] as bool),
            ),
        ],
        sessions: <PlanSessionsCompanion>[
          if (week != null)
            for (final s in sessionRows(plan, week, 'u')) sessionFromBackup(s),
        ],
      );
      return (await DriftPlanStore(db).loadActivePlan())!;
    }

    test('and through the backup rows and a restore', () async {
      // Not a round number, so single precision changes it.
      final profile = racing(raceIn(kMaxPlanWeeks), weekly: 41237.3);
      final repo = PlanRepository(store: InMemoryPlanStore(), now: () => now);
      final plan = await repo.create(profile);
      final week = await repo.weekFor(plan, plan.skeleton.weeks.first);

      final weeks = weekRows(plan, 'u');
      expect(planRow(plan, 'u')['weeks'], kMaxPlanWeeks);
      expect(weeks, hasLength(kMaxPlanWeeks));
      expect(weeks.map((w) => w['id']).toSet(), hasLength(kMaxPlanWeeks));

      final back = await restored(plan, week: week);
      expect(back.skeleton.weeks, hasLength(kMaxPlanWeeks));
      expect(
        back.skeleton.weeks.where((w) => w.easyOnly),
        hasLength(kMaxPlanWeeks - 24),
      );
      expect(back.weekIndexOn(profile.eventDate!), kMaxPlanWeeks);
    });

    test('every length of far plan gets its own base weeks back', () {
      for (var weeks = 6; weeks <= kMaxPlanWeeks; weeks++) {
        final profile = racing(raceIn(weeks));
        final built = buildSkeleton(profile, now: now).weeks;
        final loaded = markBaseWeeks(<SkeletonWeek>[
          for (final w in built)
            SkeletonWeek(
              index: w.index,
              phase: w.phase,
              volumeMeters: w.volumeMeters,
              longRunMeters: w.longRunMeters,
              isDeload: w.isDeload,
            ),
        ], profile);
        expect(
          loaded.map((w) => w.easyOnly),
          built.map((w) => w.easyOnly),
          reason: '$weeks weeks',
        );
      }
    });

    // Before 2.0.0 the model laid out a far race's arc, at any length, and a
    // week of it that is not a down week has a quality session.
    group('a 30-week plan the model laid out before 2.0.0', () {
      StoredPlan modelMade(double Function(int week) volume) => StoredPlan(
        id: 'before',
        profile: racing(raceIn(30)),
        startDate: start,
        skeleton: PlanSkeleton(
          weeks: <SkeletonWeek>[
            for (var i = 1; i <= 30; i++)
              SkeletonWeek(
                index: i,
                phase: i <= 12
                    ? Phase.base
                    : i <= 22
                    ? Phase.build
                    : i <= 28
                    ? Phase.peak
                    : Phase.taper,
                volumeMeters: volume(i),
                longRunMeters: volume(i) * 0.33,
                isDeload: i % 4 == 0 && i < 29,
              ),
          ],
        ),
      );

      final arcs = <String, StoredPlan>{
        'climbing': modelMade(
          (i) => i % 4 == 0 && i < 29 ? 30000 : 40000 + i * 500,
        ),
        // The volume the base holds, but not the base: its down weeks are
        // elsewhere.
        'level': modelMade((i) => i % 4 == 0 && i < 29 ? 28000 : 40000),
      };

      void hasNoBase(StoredPlan before, StoredPlan back) {
        expect(back.skeleton.weeks, hasLength(30));
        for (final (i, w) in back.skeleton.weeks.indexed) {
          final was = before.skeleton.weeks[i];
          final why = 'week ${w.index}';
          expect(w.easyOnly, isFalse, reason: why);
          expect(w.volumeMeters, closeTo(was.volumeMeters, 1), reason: why);
          expect(w.isDeload, was.isDeload, reason: why);
          if (i >= 6) continue;
          expect(
            buildFallbackWeek(
              w,
              back.profile,
            ).sessions.any((s) => s.kind.isHard),
            !w.isDeload,
            reason: '$why keeps its quality session',
          );
        }
      }

      for (final MapEntry(key: name, value: plan) in arcs.entries) {
        test('$name, loads as it was saved', () async {
          await DriftPlanStore(db).savePlan(plan);
          hasNoBase(plan, (await DriftPlanStore(db).loadActivePlan())!);
        });

        test('$name, is restored as it was saved', () async {
          hasNoBase(plan, await restored(plan));
        });
      }
    });
  });

  group('with the model', () {
    final profile = racing(raceIn(39));

    test('the arc is laid out in Dart, and the model is not asked', () async {
      final client = _Client();
      final result = await PlanService(
        client: client,
        now: () => now,
      ).generateSkeleton(profile);
      expect(client.skeletonsAsked, 0);
      expect(result.source, PlanSource.rule);
      expect(result.plan.weeks, hasLength(39));
    });

    test('24 weeks is still the model\'s to lay out', () async {
      final client = _Client();
      await PlanService(
        client: client,
        now: () => now,
      ).generateSkeleton(racing(raceIn(24)));
      expect(client.skeletonsAsked, 2);
    });

    test('a base week with quality in it is asked for again', () async {
      final slot = buildSkeleton(profile, now: now).weeks.first;
      final client = _Client(
        week: (slot, profile) {
          final easy = buildFallbackWeek(slot, profile);
          return TrainingWeek(
            skeletonIndex: slot.index,
            sessions: <PlannedSession>[
              for (final (i, s) in easy.sessions.indexed)
                PlannedSession(
                  weekday: s.weekday,
                  kind: i == 0 ? SessionKind.threshold : s.kind,
                  distanceMeters: s.distanceMeters,
                ),
            ],
          );
        },
      );
      final result = await PlanService(
        client: client,
        now: () => now,
      ).generateWeek(slot, profile);
      expect(client.told.last.join(), contains('quality_in_base_week'));
      expect(result.source, PlanSource.fallback);
      expect(result.plan.sessions.any((s) => s.kind.isHard), isFalse);
    });

    test('the request says a base week has no quality sessions', () {
      final weeks = buildSkeleton(profile, now: now).weeks;
      expect(skeletonWeekToJson(weeks.first)['quality_sessions'], 0);
      expect(
        skeletonWeekToJson(weeks.last).containsKey('quality_sessions'),
        isFalse,
      );
    });

    test(
      'a runner with no subscription is refused, and nothing is stored',
      () async {
        final store = InMemoryPlanStore();
        final repo = PlanRepository(
          store: store,
          generator: PlanService(
            client: _Client(refuse: const CoachNotEntitledException()),
            now: () => now,
          ),
          now: () => now,
        );
        await expectLater(
          repo.create(profile),
          throwsA(isA<CoachNotEntitledException>()),
        );
        expect(await store.loadActivePlan(), isNull);
      },
    );
  });

  group('the reveal', () {
    Future<void> pump(WidgetTester tester, List<Violation> violations) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: PlanRevealScreen(
            build: () async => throw PlanRejectedException(violations),
            onDone: (_) {},
            onChangeDetails: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('does not call a plan of the wrong length too close', (
      tester,
    ) async {
      final profile = racing(raceIn(39));
      final result = validateSkeleton(
        buildSkeleton(profile, now: now, weeks: 24),
        profile,
        startDate: start,
      );
      await pump(tester, result.violations);
      expect(find.text(kRaceTooCloseMessage), findsNothing);
      expect(find.text('Check the details'), findsOneWidget);
    });

    testWidgets('still says so of a race that is', (tester) async {
      final profile = racing(raceIn(3));
      final result = validateSkeleton(
        buildSkeleton(profile, now: now),
        profile,
        startDate: start,
      );
      await pump(tester, result.violations);
      expect(find.text(kRaceTooCloseMessage), findsOneWidget);
    });
  });
}
