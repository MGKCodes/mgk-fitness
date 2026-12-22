import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_backup_rows.dart';
import 'package:mgk_run/src/features/coaching/data/plan_mappers.dart';
import 'package:mgk_run/src/features/coaching/data/session_step_json.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_validator.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';

/// A session's steps survive the phone's database and the backup, exactly, and
/// a row that has none or has bad ones is still a usable session.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  final created = DateTime(2026, 7, 26);

  StoredPlan aPlan({Duration? trial = const Duration(minutes: 22)}) {
    final profile = RunnerProfile(
      goalDistanceMeters: 42195,
      eventDate: DateTime(2026, 11, 15),
      currentWeeklyMeters: 40000,
      longestRecentMeters: 18000,
      daysPerWeek: 5,
      availableWeekdays: const <int>{1, 2, 4, 6, 7},
      timeTrialDistanceMeters: trial == null ? null : 5000,
      timeTrialDuration: trial,
    );
    return StoredPlan(
      id: 'plan-1',
      profile: profile,
      skeleton: buildSkeleton(profile, now: created),
      startDate: mondayOf(created),
    );
  }

  /// One of everything that is run, with steps, across a week.
  TrainingWeek everyKind(StoredPlan plan) {
    final paces = pacesFor(plan.profile);
    final kinds = SessionKind.values.where((k) => k.isRun).toList();
    return TrainingWeek(
      skeletonIndex: 1,
      sessions: <PlannedSession>[
        for (final (i, kind) in kinds.indexed)
          withDerivedSteps(
            PlannedSession(weekday: i + 1, kind: kind, distanceMeters: 8046.72),
            paces,
          ),
      ],
    );
  }

  /// [week] as it comes back from the backup onto an empty phone: through the
  /// real rows, and through JSON text, which is how they travel.
  Future<TrainingWeek?> restored(
    StoredPlan plan,
    TrainingWeek week, {
    void Function(Map<String, dynamic> row)? change,
  }) async {
    await DriftPlanStore(db).savePlan(plan);
    final rows = <Map<String, dynamic>>[
      for (final row in sessionRows(plan, week, 'u1'))
        jsonDecode(jsonEncode(row)) as Map<String, dynamic>,
    ];
    for (final row in rows) {
      change?.call(row);
    }
    await db.restorePlan(
      plan: PlansCompanion.insert(
        id: 'ignored',
        startDate: plan.startDate,
        weeks: 1,
        currentWeeklyM: 0,
        longestRecentM: 0,
        daysPerWeek: 1,
        availableWeekdays: '1',
        status: const Value(planStatusSuperseded),
      ),
      weeks: const <PlanWeeksCompanion>[],
      sessions: <PlanSessionsCompanion>[
        for (final row in rows) sessionFromBackup(row),
      ],
    );
    return DriftPlanStore(db).loadWeek(plan, week.skeletonIndex);
  }

  void expectSameSteps(TrainingWeek? loaded, TrainingWeek week) {
    expect(loaded, isNotNull);
    expect(loaded!.sessions, hasLength(week.sessions.length));
    for (final s in week.runs) {
      expect(loaded.runOn(s.weekday)!.steps, s.steps, reason: s.kind.name);
    }
  }

  test(
    'steps read back exactly after a restart, with paces and without',
    () async {
      for (final trial in <Duration?>[const Duration(minutes: 22), null]) {
        final plan = aPlan(trial: trial);
        final week = everyKind(plan);
        final store = DriftPlanStore(db);
        await store.savePlan(plan);
        await store.saveWeek(plan, week);
        expectSameSteps(await DriftPlanStore(db).loadWeek(plan, 1), week);
      }
    },
  );

  test('steps come back exactly from the backup', () async {
    final plan = aPlan();
    final week = everyKind(plan);
    expectSameSteps(await restored(plan, week), week);
  });

  test('the test above is not passing by deriving them again', () async {
    // Steps no rule here would give, which are still sound for their session.
    const own = <SessionStep>[
      SingleStep.distance(
        role: StepRole.warmUp,
        meters: 1234.5,
        effort: SessionKind.easy,
      ),
      SingleStep.time(
        role: StepRole.work,
        duration: Duration(minutes: 20, milliseconds: 500),
        estimatedMeters: 4000.1,
        effort: SessionKind.threshold,
      ),
    ];
    const week = TrainingWeek(
      skeletonIndex: 1,
      sessions: <PlannedSession>[
        PlannedSession(
          weekday: 2,
          kind: SessionKind.threshold,
          distanceMeters: 5234.6,
          steps: own,
        ),
      ],
    );
    final plan = aPlan();
    final store = DriftPlanStore(db);
    await store.savePlan(plan);
    await store.saveWeek(plan, week);
    expect((await store.loadWeek(plan, 1))!.runOn(2)!.steps, own);
  });

  test('a session stored before 2.0.0 loads with no steps', () async {
    final plan = aPlan();
    final week = everyKind(plan);
    await DriftPlanStore(db).savePlan(plan);
    await db.replaceWeekSessions(
      planId: plan.id,
      weekNumber: 1,
      sessions: <PlanSessionsCompanion>[
        for (final s in week.runs)
          PlanSessionsCompanion.insert(
            planId: plan.id,
            weekNumber: 1,
            weekday: s.weekday,
            scheduledDate: plan.dateFor(weekIndex: 1, weekday: s.weekday),
            kind: sessionKindToWire(s.kind),
            targetDistanceM: Value(s.distanceMeters),
          ),
      ],
    );
    final loaded = await DriftPlanStore(db).loadWeek(plan, 1);
    for (final s in loaded!.runs) {
      expect(s.steps, isEmpty);
      expect(stepFaults(s), isEmpty);
    }
  });

  test('a backup made before 2.0.0 restores with no steps', () async {
    final plan = aPlan();
    final week = everyKind(plan);
    for (final change in <void Function(Map<String, dynamic>)>[
      (row) => row['structure_json'] = null,
      (row) => row.remove('structure_json'),
    ]) {
      final loaded = await restored(plan, week, change: change);
      expect(loaded!.runs, hasLength(week.sessions.length));
      expect(loaded.runs.every((s) => s.steps.isEmpty), isTrue);
      await db.delete(db.planSessions).go();
    }
  });

  test('steps that cannot be used are derived again, not an error', () async {
    final plan = aPlan();
    final week = everyKind(plan);
    final intervals = stepsToJson(
      deriveSteps(kind: SessionKind.interval, distanceMeters: 5000),
    );
    final repeat = intervals![1];
    final bad = <Object?>[
      'not steps',
      7,
      <String, dynamic>{'steps': <Object?>[]},
      <Object?>[null],
      <Object?>[
        <String, dynamic>{'role': 'sprint', 'effort': 'easy', 'distance_m': 1},
      ],
      <Object?>[
        <String, dynamic>{'role': 'steady', 'effort': 'easy'},
      ],
      <Object?>[
        <String, dynamic>{...repeat, 'count': 'five'},
      ],
      // Readable, and the wrong length for every session here.
      intervals,
    ];
    for (final json in bad) {
      final loaded = await restored(
        plan,
        week,
        change: (row) => row['structure_json'] = json,
      );
      expectSameSteps(loaded, week);
      await db.delete(db.planSessions).go();
    }
  });

  test('text that is not JSON is derived again too', () async {
    final plan = aPlan();
    final week = everyKind(plan);
    final store = DriftPlanStore(db);
    await store.savePlan(plan);
    await store.saveWeek(plan, week);
    await db.customStatement("UPDATE plan_sessions SET structure_json = '[{'");
    expectSameSteps(await store.loadWeek(plan, 1), week);
  });

  test('an easy run that comes back with reps in it loses them', () async {
    final plan = aPlan();
    final paces = pacesFor(plan.profile);
    final week = TrainingWeek(
      skeletonIndex: 1,
      sessions: <PlannedSession>[
        PlannedSession(
          weekday: 2,
          kind: SessionKind.easy,
          distanceMeters: 8000,
          steps: deriveSteps(
            kind: SessionKind.interval,
            distanceMeters: 8000,
            paces: paces,
          ),
        ),
      ],
    );
    final steps = (await restored(plan, week))!.runOn(2)!.steps;
    expect(
      steps,
      deriveSteps(kind: SessionKind.easy, distanceMeters: 8000, paces: paces),
    );
  });

  test(
    'a stored time trial of nothing does not stop a week being built',
    () async {
      final plan = aPlan(trial: Duration.zero);
      final store = DriftPlanStore(db);
      await store.savePlan(plan);
      final loaded = (await store.loadActivePlan())!;
      expect(loaded.profile.timeTrialDuration, Duration.zero);
      final slot = loaded.skeleton.weeks.first;
      final week = buildFallbackWeek(slot, loaded.profile);
      expect(week.runs.every((s) => s.steps.isNotEmpty), isTrue);
      expect(validateWeek(week, slot, loaded.profile).isValid, isTrue);
    },
  );

  test('a session with no steps clears the ones that were backed up', () {
    final plan = aPlan();
    final row = sessionRows(
      plan,
      const TrainingWeek(
        skeletonIndex: 1,
        sessions: <PlannedSession>[
          PlannedSession(
            weekday: 2,
            kind: SessionKind.easy,
            distanceMeters: 5000,
          ),
        ],
      ),
      'u1',
    ).single;
    expect(row.containsKey('structure_json'), isTrue);
    expect(row['structure_json'], isNull);
  });

  test('the model is not sent the steps', () {
    final json = jsonEncode(trainingWeekToJson(everyKind(aPlan())));
    expect(json, isNot(contains('steps')));
    expect(json, isNot(contains('duration_s')));
  });

  test('the backup already has the column: jsonb, nullable, never dropped', () {
    // No migration came with this. The column was made with the table and had
    // never been written, so this is what says the push will not be refused.
    final files = Directory(
      '../../supabase/migrations',
    ).listSync().whereType<File>();
    final baseline = files
        .singleWhere((f) => f.path.endsWith('_baseline.sql'))
        .readAsStringSync();
    final from = baseline.indexOf('create table runio.plan_sessions (');
    expect(from, isNonNegative);
    expect(
      baseline.substring(from, baseline.indexOf(');', from)),
      matches(RegExp(r'\n\s+structure_json jsonb,')),
    );
    for (final file in files) {
      expect(
        file.readAsStringSync().toLowerCase(),
        isNot(
          matches(RegExp(r'(drop|rename) column (if exists )?structure_json')),
        ),
        reason: file.path,
      );
    }
  });
}
