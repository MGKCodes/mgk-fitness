import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_lookup_reader.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup_answers.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';

/// **What a lookup may take off this phone**, off the real database with every
/// field of it filled in.
///
/// The published policy names what the coach is sent. An answer that carried a
/// note, a place or a heart rate would make it untrue without a line of the
/// policy changing.
class _Broken extends RunEditor {
  _Broken({required super.db});

  @override
  Future<List<RunSplit>> splitsOf(String runId) => throw StateError('no');

  @override
  Future<RunDraft?> draftOf(String runId) => throw StateError('no');
}

class _BrokenPlans extends DriftPlanStore {
  _BrokenPlans(super.db);

  @override
  Future<StoredPlan?> loadActivePlan() =>
      throw const PlanStoreException('unreadable');
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  final now = DateTime(2026, 12, 23, 9);
  final monday = DateTime(2026, 12, 21, 7);

  Future<StoredPlan> aPlan(PlanStore store, {bool commitments = false}) =>
      PlanRepository(store: store, now: () => DateTime(2026, 12, 7)).create(
        RunnerProfile(
          goalDistanceMeters: commitments ? null : 21097.5,
          eventDate: commitments ? null : DateTime(2027, 3, 14),
          currentWeeklyMeters: 38000,
          longestRecentMeters: 14000,
          daysPerWeek: 5,
          availableWeekdays: const <int>{1, 2, 4, 6, 7},
          timeTrialDistanceMeters: 5000,
          timeTrialDuration: const Duration(minutes: 22),
          // With a name in it: the plan is the one row a reader loads that
          // holds words about the runner.
          injuryNotes: 'Secretname has a bad achilles',
          commitments: commitments
              ? const <PlanCommitment>[
                  PlanCommitment(
                    weekday: 1,
                    label: 'Secretplace parkrun',
                    distanceMeters: 5000,
                  ),
                ]
              : const <PlanCommitment>[],
        ),
      );

  /// A race on Monday with everything a run can hold.
  Future<String> aRunWithEverything() async {
    final editor = RunEditor(db: db, now: () => now);
    final id = await editor.add(
      RunDraft(
        startedAt: monday,
        duration: const Duration(minutes: 25),
        distanceMeters: 5000,
        rpe: 6,
        avgHr: 151,
        notes: 'Secretnote about my knee',
      ),
    );
    await editor.markRace(
      id,
      const RunRace(
        distanceMeters: 5000,
        officialTime: Duration(minutes: 24, seconds: 50),
        name: 'Secretplace Dash',
      ),
    );
    await (db.update(db.runs)..where((r) => r.id.equals(id))).write(
      const RunsCompanion(
        maxHr: Value(178),
        caloriesEst: Value(433),
        cadence: Value(167),
        steps: Value(7654),
        elevationGainM: Value(88),
        elevationMaxM: Value(299),
        heartAvgBpm: Value(163),
        heartMaxBpm: Value(184),
        activeEnergyKcal: Value(391),
        source: Value('healthkit'),
        externalId: Value('secret-device-id'),
      ),
    );
    await db.replaceRunSplits(id, <RunSplitsCompanion>[
      for (var i = 1; i <= 5; i++)
        RunSplitsCompanion.insert(
          runId: id,
          seq: i,
          distanceM: 1000,
          durationS: 302 - i,
          avgHr: Value(140 + i),
          heartAvgBpm: Value(170 + i),
        ),
    ]);
    await db.addRunPoint(
      RunPointsCompanion.insert(
        runId: id,
        seq: 1,
        lat: 51.2345,
        lng: -0.6789,
        accuracyM: 5,
        timestamp: monday,
      ),
    );
    return id;
  }

  CoachLookupReader reader({
    PlanStore? store,
    RunEditor? editor,
    Future<List<RunSummary>> Function()? runs,
  }) => CoachLookupReader(
    plans: PlanRepository(store: store ?? DriftPlanStore(db), now: () => now),
    runs: runs ?? DriftRunRepository(db).fetchRuns,
    editor: editor ?? RunEditor(db: db, now: () => now),
  );

  final lookups = <CoachLookup>[
    DayLookup(DateTime(2026, 12, 21)),
    RunsBetween(DateTime(2026, 12, 14), DateTime(2026, 12, 23)),
    RunsBetween(DateTime(2026, 10, 1), DateTime(2026, 12, 23)),
    const WeekLookup(3),
    const RecordsLookup(),
  ];

  for (final commitments in <bool>[false, true]) {
    test('nothing but the fixed list, '
        '${commitments ? 'keeping a habit' : 'with a race ahead'}', () async {
      final plan = await aPlan(DriftPlanStore(db), commitments: commitments);
      final id = await aRunWithEverything();
      // As Today does when it draws this week.
      await PlanRepository(
        store: DriftPlanStore(db),
        now: () => now,
      ).weekFor(plan, plan.weekOn(now));

      final answers = <String>[
        for (final lookup in lookups) (await reader().answer(lookup, now)).text,
      ];
      // They did find the run, so what follows is not true of nothing.
      expect(answers[0], contains('5 km in 25:00 at 5:00 /km'));
      expect(answers[0], contains('5:01, 5:00, 4:59, 4:58 and 4:57'));
      expect(answers[0], contains('the effort at 6 out of 10'));
      expect(
        answers[1],
        contains(
          'Monday 21 December: 5 km in 25:00 at 5:00 /km (a race, official '
          'time 24:50). They put the effort at 6 out of 10.',
        ),
      );
      expect(answers[2], contains('By the week'));
      expect(answers[2], isNot(contains('effort')));
      expect(answers[3], contains('They ran 5 km in 25:00'));
      expect(answers[4], contains('5K in 24:50'));

      final said = answers.join('\n').toLowerCase();
      for (final never in <String>[
        'secret', // the note, the race's name, a session's label, the device
        'knee',
        'achilles', // the plan's injury notes
        'injury',
        'bad',
        'dash',
        'parkrun',
        '151', // heart rate, and the splits' own
        '178',
        '141',
        '145',
        '163', // what the live workout measured, and its splits
        '184',
        '171',
        '175',
        '391',
        'heart',
        'bpm',
        '433', // calories
        'calorie',
        'kcal',
        '167', // cadence
        'cadence',
        '7654', // steps taken
        '88', // elevation
        '299',
        'elevation',
        '51.2', // the route
        '0.67',
        'latitude',
        'healthkit',
        id.toLowerCase(),
        plan.id.toLowerCase(),
        'null',
        'instance of',
      ]) {
        expect(said, isNot(contains(never)), reason: never);
      }
    });
  }

  test('a week the plan does not have is not looked at', () async {
    await aPlan(DriftPlanStore(db));
    final beyond = await reader().answer(const WeekLookup(99), now);
    expect(beyond.text, startsWith('The plan has no week 99.'));
    expect(beyond.looked, isFalse);
    expect((await reader().answer(const WeekLookup(3), now)).looked, isTrue);
  });

  test('a rhythm changed since does not rewrite what past days had', () async {
    final store = DriftPlanStore(db);
    final plan = await aPlan(store, commitments: true);
    final repository = PlanRepository(store: store, now: () => now);
    await repository.weekFor(plan, plan.skeleton.weeks.first);
    final weeks = plan.skeleton.weeks.length;
    final past = DateTime(2026, 12, 7); // week 1, the first time round
    final next = addDays(past, weeks * 7 + 1); // and the second

    Future<String> about(DateTime date, DateTime on) async =>
        (await reader().answer(DayLookup(date), on)).text;

    expect(await about(past, now), contains('The session set for that day:'));
    final later = await about(past, next);
    expect(later, startsWith('They did not run on Monday 7 December'));
    expect(later, endsWith('is no longer kept.'));
    expect(
      await about(addDays(past, weeks * 7), next),
      contains('The session set for that day:'),
    );
  });

  test(
    'a plan stored before 2.0.0 gains its steps, and nothing else',
    () async {
      final store = DriftPlanStore(db);
      final plan = await aPlan(store);
      await PlanRepository(
        store: store,
        now: () => now,
      ).weekFor(plan, plan.skeleton.weeks[3]);
      await db.customStatement(
        'UPDATE plan_sessions SET structure_json = NULL',
      );
      final before = await db.select(db.planSessions).get();
      expect(before, isNotEmpty);

      await reader().answer(const WeekLookup(4), now);
      await reader().answer(const WeekLookup(5), now);

      final after = await db.select(db.planSessions).get();
      expect(after.any((r) => r.structureJson != null), isTrue);
      expect(<Object>[
        for (final row in after) row.copyWith(structureJson: const Value(null)),
      ], before);
      // A second look finds them there.
      await reader().answer(const WeekLookup(4), now);
      expect(await db.select(db.planSessions).get(), after);
    },
  );

  test('looking at a week does not write one', () async {
    final store = DriftPlanStore(db);
    final plan = await aPlan(store);
    final text = (await reader().answer(const WeekLookup(9), now)).text;

    expect(text, contains('have not been written yet'));
    expect(await store.loadWeek(plan, 9), isNull);
  });

  group('what will not load', () {
    test('is said, for each of the four', () async {
      for (final lookup in lookups) {
        final found = await reader(
          runs: () async => throw StateError('unreadable'),
        ).answer(lookup, now);
        expect(found.text, lookupUnreadable);
        expect(found.looked, isFalse);
      }
    });

    test('and so is what never comes back', () async {
      final found = await CoachLookupReader(
        plans: PlanRepository(store: DriftPlanStore(db)),
        runs: () => Completer<List<RunSummary>>().future,
      ).answer(const RecordsLookup(), now);
      expect(found.text, lookupUnreadable);
      expect(found.looked, isFalse);
    });

    test('a run still answers without its splits and effort', () async {
      await aRunWithEverything();
      final found = await reader(
        editor: _Broken(db: db),
      ).answer(DayLookup(DateTime(2026, 12, 21)), now);
      expect(
        found.text,
        'On Monday 21 December they ran 5 km in 25:00 at 5:00 /km (a race, '
        'official time 24:50).',
      );
      expect(found.looked, isTrue);
      expect(
        (await reader(editor: _Broken(db: db)).answer(lookups[1], now)).text,
        endsWith('at 5:00 /km (a race, official time 24:50).'),
      );
    });

    test(
      'and without the plan, which is not the same as having none',
      () async {
        await aRunWithEverything();
        final broken = reader(store: _BrokenPlans(db));
        expect(
          (await broken.answer(DayLookup(DateTime(2026, 12, 21)), now)).text,
          endsWith('What was set for the day could not be read.'),
        );
        expect(
          (await broken.answer(const WeekLookup(1), now)).text,
          lookupUnreadable,
        );
      },
    );
  });

  test('a build with no log has no runs, and no fault', () async {
    final found = await CoachLookupReader(
      plans: PlanRepository(store: DriftPlanStore(db)),
    ).answer(const RecordsLookup(), now);
    expect(found.text, 'They have not logged any runs, so none yet.');
  });
}
