import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_backup_rows.dart';
import 'package:mgk_run/src/features/coaching/data/plan_mappers.dart';
import 'package:mgk_run/src/features/coaching/data/session_step_json.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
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

  // Steps no rule here would give, which are still sound for their session. If
  // the store or the backup lost or garbled them, the load would derive others.
  const own = <SessionStep>[
    SingleStep.distance(
      role: StepRole.warmUp,
      meters: 1234.5,
      effort: SessionKind.easy,
      pace: PaceBand(
        fast: Pace.secondsPerKilometer(355.123456789),
        slow: Pace.secondsPerKilometer(401.7),
      ),
    ),
    RepeatStep(
      count: 3,
      work: SingleStep.time(
        role: StepRole.work,
        duration: Duration(minutes: 5, milliseconds: 500),
        estimatedMeters: 1100.1,
        effort: SessionKind.threshold,
      ),
      recovery: SingleStep.time(
        role: StepRole.recovery,
        duration: Duration(seconds: 75),
        estimatedMeters: 200.2,
        effort: SessionKind.recovery,
      ),
    ),
    SingleStep.distance(
      role: StepRole.coolDown,
      meters: 777,
      effort: SessionKind.easy,
    ),
  ];
  const ownWeek = TrainingWeek(
    skeletonIndex: 1,
    sessions: <PlannedSession>[
      PlannedSession(
        weekday: 2,
        kind: SessionKind.threshold,
        distanceMeters: 5912.4,
        steps: own,
      ),
    ],
  );

  test('steps come back from the backup as sent, not derived again', () async {
    final plan = aPlan();
    expect(stepFaults(ownWeek.sessions.single), isEmpty);
    expect((await restored(plan, ownWeek))!.runOn(2)!.steps, own);
    await db.delete(db.planSessions).go();
    final week = everyKind(plan);
    expectSameSteps(await restored(plan, week), week);
  });

  test('and from the phone as saved, not derived again', () async {
    final plan = aPlan();
    final store = DriftPlanStore(db);
    await store.savePlan(plan);
    await store.saveWeek(plan, ownWeek);
    expect((await store.loadWeek(plan, 1))!.runOn(2)!.steps, own);
  });

  Future<void> logRun(DateTime at, {double meters = 5000, bool done = true}) =>
      db.upsertRun(
        RunsCompanion.insert(
          id: 'run-${at.toIso8601String()}',
          startedAt: at,
          endedAt: Value(done ? at.add(const Duration(minutes: 30)) : null),
          durationS: 1800,
          distanceM: meters,
          source: 'gps',
          type: 'easy',
        ),
      );

  group('a week from before 2.0.0, with no steps on any day', () {
    final clears = <void Function(Map<String, dynamic>)>[
      (row) => row['structure_json'] = null,
      (row) => row.remove('structure_json'),
    ];

    test('gets them on the days still to be run, and only those', () async {
      final plan = aPlan();
      final full = everyKind(plan);
      // Day 7 is left as rest.
      final week = TrainingWeek(
        skeletonIndex: 1,
        sessions: full.sessions.where((s) => s.weekday != 7).toList(),
      );
      DateTime on(int day) => plan.dateFor(weekIndex: 1, weekday: day);
      // Day 2 was run, at another distance and never marked done. The rest is
      // near misses: last week, next week, and runs that are not in the log.
      await logRun(on(2).add(const Duration(hours: 23)));
      await logRun(on(1).subtract(const Duration(minutes: 1)));
      await logRun(on(7).add(const Duration(days: 1, hours: 7)));
      await logRun(on(3).add(const Duration(hours: 7)), done: false);
      await logRun(on(4).add(const Duration(hours: 7)), meters: 0);

      for (final change in clears) {
        final loaded = (await restored(plan, week, change: change))!;
        for (final s in week.runs) {
          expect(
            loaded.runOn(s.weekday)!.steps,
            s.weekday == 2 ? isEmpty : s.steps,
            reason: 'weekday ${s.weekday}',
          );
        }
        expect(loaded.sessionOn(7), isNull);

        final again = (await DriftPlanStore(db).loadWeek(plan, 1))!;
        for (final s in loaded.runs) {
          expect(again.runOn(s.weekday)!.steps, s.steps);
        }
        await db.delete(db.planSessions).go();
      }
    });

    /// Counts the changes made to session rows from here on.
    Future<Future<int> Function()> countWrites() async {
      await db.customStatement('CREATE TABLE writes (weekday INTEGER)');
      await db.customStatement(
        'CREATE TRIGGER count_writes AFTER UPDATE ON plan_sessions '
        'BEGIN INSERT INTO writes VALUES (new.weekday); END',
      );
      return () async =>
          (await db
                  .customSelect('SELECT COUNT(*) AS n FROM writes')
                  .getSingle())
              .read<int>('n');
    }

    Future<List<PlanSessionRow>> rowsOf(StoredPlan plan) =>
        db.sessionsForWeek(plan.id, 1);

    /// [week] on the phone the way 1.x left it, not yet loaded.
    Future<void> leftBy1x(StoredPlan plan, TrainingWeek week) async {
      final store = DriftPlanStore(db);
      await store.savePlan(plan);
      await store.saveWeek(plan, week);
      await db.customStatement(
        "UPDATE plan_sessions SET structure_json = NULL, status = 'skipped'",
      );
    }

    test('a day keeps the steps it showed after it has been run', () async {
      final plan = aPlan();
      final week = everyKind(plan);
      DateTime on(int day) => plan
          .dateFor(weekIndex: 1, weekday: day)
          .add(const Duration(hours: 7));
      await leftBy1x(plan, week);
      await logRun(on(1));
      final before = await rowsOf(plan);

      final morning = (await DriftPlanStore(db).loadWeek(plan, 1))!;
      expect(morning.runOn(1)!.steps, isEmpty);
      expect(morning.runOn(5)!.steps, week.runOn(5)!.steps);

      // Saved at that load, with nothing else on any row changed.
      final after = await rowsOf(plan);
      for (final (i, row) in after.indexed) {
        final day = row.weekday;
        expect(
          row.structureJson,
          day == 1 ? isNull : encodeSteps(week.runOn(day)!.steps),
        );
        expect(row.copyWith(structureJson: const Value(null)), before[i]);
      }

      await logRun(on(5));
      final evening = (await DriftPlanStore(db).loadWeek(plan, 1))!;
      expect(evening.runOn(5)!.steps, week.runOn(5)!.steps);
      expect(evening.runOn(1)!.steps, isEmpty);
    });

    test('is written once, however often it is loaded', () async {
      final plan = aPlan();
      final week = everyKind(plan);
      await leftBy1x(plan, week);
      await logRun(plan.dateFor(weekIndex: 1, weekday: 1));
      final writes = await countWrites();
      await DriftPlanStore(db).loadWeek(plan, 1);
      expect(await writes(), week.sessions.length - 1);
      await DriftPlanStore(db).loadWeek(plan, 1);
      expect(await writes(), week.sessions.length - 1);
    });

    test('a week built in 2.0.0 is not written when it is loaded', () async {
      final plan = aPlan();
      final store = DriftPlanStore(db);
      await store.savePlan(plan);
      await store.saveWeek(plan, everyKind(plan));
      final writes = await countWrites();
      await store.loadWeek(plan, 1);
      expect(await writes(), 0);
    });

    test('loads with its steps even when they cannot be saved', () async {
      final plan = aPlan();
      final week = everyKind(plan);
      await leftBy1x(plan, week);
      await db.customStatement(
        'CREATE TRIGGER refuse BEFORE UPDATE ON plan_sessions '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      expectSameSteps(await DriftPlanStore(db).loadWeek(plan, 1), week);
      expect(
        (await rowsOf(plan)).every((r) => r.structureJson == null),
        isTrue,
      );
    });

    test('a day changed since it was read is left alone', () async {
      final plan = aPlan();
      final week = everyKind(plan);
      await leftBy1x(plan, week);
      final read = await rowsOf(plan);
      await db.customStatement(
        "UPDATE plan_sessions SET kind = 'strength', target_distance_m = 0 "
        'WHERE weekday = 5',
      );
      await db.fillSessionSteps(<PlanSessionRow, String>{
        for (final row in read)
          row: encodeSteps(week.runOn(row.weekday)!.steps)!,
      });
      for (final row in await rowsOf(plan)) {
        expect(row.structureJson, row.weekday == 5 ? isNull : isNotNull);
      }
    });

    test('a strength day still has none', () async {
      final plan = aPlan();
      final store = DriftPlanStore(db);
      await store.savePlan(plan);
      await store.saveWeek(
        plan,
        const TrainingWeek(
          skeletonIndex: 1,
          sessions: <PlannedSession>[
            PlannedSession(weekday: 4, kind: SessionKind.strength),
          ],
        ),
      );
      expect((await store.loadWeek(plan, 1))!.sessionOn(4)!.steps, isEmpty);
    });

    test('a rhythm asks about this time round, not the first', () async {
      const profile = RunnerProfile(
        currentWeeklyMeters: 20000,
        longestRecentMeters: 9000,
        daysPerWeek: 3,
        availableWeekdays: <int>{2, 4, 6},
        commitments: <PlanCommitment>[
          PlanCommitment(weekday: 6, distanceMeters: 5000, timed: true),
        ],
      );
      final skeleton = buildSkeleton(profile, now: created);
      final plan = StoredPlan(
        id: 'plan-1',
        profile: profile,
        skeleton: skeleton,
        startDate: mondayOf(created),
      );
      final later = addDays(plan.startDate, skeleton.weeks.length * 7);
      final week = buildFallbackWeek(skeleton.weeks.first, profile);
      await leftBy1x(plan, week);
      await logRun(
        plan.dateFor(weekIndex: 1, weekday: 6).add(const Duration(hours: 9)),
      );

      Future<List<SessionStep>> saturday(DateTime now) async =>
          (await DriftPlanStore(
            db,
            now: () => now,
          ).loadWeek(plan, 1))!.runOn(6)!.steps;
      expect(await saturday(plan.startDate), isEmpty);
      final next = await saturday(later);
      expect(next, week.runOn(6)!.steps);

      // Saved that time round, and right for the one after it.
      await logRun(addDays(later, 5).add(const Duration(hours: 9)));
      expect(await saturday(later), next);
      expect(await saturday(addDays(later, skeleton.weeks.length * 7)), next);
    });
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
