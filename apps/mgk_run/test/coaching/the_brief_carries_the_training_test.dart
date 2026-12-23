import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/brief_training.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_brief.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

/// What the coach is told about the week, its steps, and the last run
/// (run-2.0.0.md, 5.1).
///
/// The server's ceiling is written here again on purpose: `maxCoachBriefChars`
/// is ours to change, and `MAX_BRIEF_CHARS` in `surfaces.ts` is not.
const int serverCeiling = 8000;

/// A Thursday, in week 4 of the plan below.
final DateTime thursday = DateTime(2026, 3, 26, 9);

DateTime day(int weekday, {int hour = 7}) =>
    DateTime(2026, 3, 22 + weekday, hour);

RunnerProfile profile({
  bool withTimeTrial = true,
  DateTime? race,
  PlanShapeOf shape = PlanShapeOf.block,
}) => RunnerProfile(
  goalDistanceMeters: 21097.5,
  eventDate: shape == PlanShapeOf.block ? race ?? DateTime(2026, 5, 24) : null,
  currentWeeklyMeters: 38000,
  longestRecentMeters: 14000,
  daysPerWeek: 5,
  availableWeekdays: const <int>{1, 2, 4, 6, 7},
  timeTrialDistanceMeters: withTimeTrial ? 5000 : null,
  timeTrialDuration: withTimeTrial ? const Duration(minutes: 22) : null,
);

enum PlanShapeOf { block, horizon }

StoredPlan plan({RunnerProfile? of, DateTime? start, int weeks = 12}) =>
    StoredPlan(
      id: 'plan-secret-id',
      profile: of ?? profile(),
      startDate: start ?? DateTime(2026, 3, 2),
      skeleton: PlanSkeleton(
        weeks: <SkeletonWeek>[
          for (var i = 1; i <= weeks; i++)
            SkeletonWeek(
              index: i,
              phase: Phase.build,
              volumeMeters: 40000,
              longRunMeters: 14000,
            ),
        ],
      ),
    );

TrainingWeek week(
  Map<int, (SessionKind, double)> days, {
  bool withSteps = true,
  TrainingPaces? paces,
}) {
  final plain = TrainingWeek(
    skeletonIndex: 4,
    sessions: <PlannedSession>[
      for (final MapEntry(key: weekday, value: (kind, meters)) in days.entries)
        PlannedSession(weekday: weekday, kind: kind, distanceMeters: meters),
    ],
  );
  return withSteps
      ? weekWithDerivedSteps(plain, paces ?? pacesFor(profile()))
      : plain;
}

final TrainingWeek ordinaryWeek = week(<int, (SessionKind, double)>{
  1: (SessionKind.easy, 6000),
  2: (SessionKind.threshold, 10000),
  4: (SessionKind.easy, 7000),
  5: (SessionKind.strength, 0),
  6: (SessionKind.interval, 8000),
  7: (SessionKind.long, 14000),
});

RunSummary ran(DateTime at, double meters, Duration duration, {String? id}) =>
    RunSummary(
      id: id,
      startedAt: at,
      duration: duration,
      distanceMeters: meters,
    );

List<RunSplit> splitsOf(List<int> seconds, {double last = 0}) => <RunSplit>[
  for (final (i, s) in seconds.indexed)
    RunSplit(
      index: i + 1,
      distanceMeters: 1000,
      duration: Duration(seconds: s),
    ),
  if (last > 0)
    RunSplit(
      index: seconds.length + 1,
      distanceMeters: last,
      duration: const Duration(seconds: 40),
    ),
];

/// The paragraph about the week, or null when there is none.
String? weekIn(CoachBrief brief) =>
    brief.text.split('\n\n').where((p) => p.contains('day by day')).firstOrNull;

void main() {
  final threeRuns = <RunSummary>[
    ran(day(3), 5100, const Duration(minutes: 30, seconds: 36)),
    ran(day(2), 10240, const Duration(minutes: 54, seconds: 12)),
    ran(day(1), 4100, const Duration(minutes: 24, seconds: 36)),
    ran(DateTime(2026, 3, 22, 8), 13000, const Duration(minutes: 78)),
  ];

  group('the whole brief, as the coach reads it', () {
    test('a Thursday in the middle of a block', () {
      final brief = CoachBrief.write(
        recentRuns: threeRuns,
        plan: plan(),
        week: ordinaryWeek,
        lastRunSplits: splitsOf(<int>[368, 362, 359, 355, 351], last: 100),
        lastRunEffort: 4,
        rollingSummary:
            'Works shifts, so evenings move about. A knee complains on hills. '
            'Nervous about the distance more than the time.',
        now: thursday,
      );
      expect(
        brief.text,
        '''
They are in week 4 of 12 of a 21 km block. They are 59 days out from the event. This is a build week of about 40 km.

They can run on Monday, Tuesday, Thursday, Saturday and Sunday. They have said they cannot run on Wednesday and Friday, so do not offer to move a session onto those days — say plainly that it is not one of their days and ask which of theirs to use instead.

This week, day by day. A run is checked against its session by distance only. Whether they ran the steps as set is not known, so ask.
Monday: Easy run, 6 km at 5:47 to 6:15 /km. They ran 4.1 km in 24:36 at 6:00 /km, which is off the distance asked for.
Tuesday: Threshold run, 10 km. 2.5 km easy to warm up, then 5 × 1 km at 4:34 to 4:44 /km, and 90 seconds of jogging after each, then 1.5 km easy to cool down. They ran 10.2 km in 54:12 at 5:18 /km, which counts as the distance asked for.
Wednesday: Nothing was set. They ran 5.1 km in 30:36 at 6:00 /km.
Today, Thursday: Easy run, 7 km at 5:47 to 6:15 /km. No run is logged for it yet.
Friday: Strength.
Saturday: Intervals, 8 km. 2.5 km easy to warm up, then 4 × 800 m at 4:16 to 4:26 /km, and 2 minutes of jogging after each, then 1 km easy to cool down.
Sunday: Long run, 14 km at 5:47 to 6:15 /km.
They have run 19.4 km this week, and 29 km is still set.

Their last run was yesterday: 5.1 km at 6:00 /km. Its splits, each 1 km and given as pace per kilometre, were 6:08, 6:02, 5:59, 5:55 and 5:51. They put the effort at 4 out of 10. Over the past seven days they have run 4 times, 32.4 km in total. Before that, 10.2 km 2 days ago, 4.1 km 3 days ago and 13 km 4 days ago. Those are their most recent runs, and the dates are as given. Do not describe a run as more recent than its date here.

Their reference effort is 5 km in 22:00, which puts easy running around 6:01 /km and threshold around 4:39 /km. On that form the projections are 10 km in about 45:52, 21 km in about 1:41:12 and 42 km in about 3:31:00 if the endurance is there.

Works shifts, so evenings move about. A knee complains on hills. Nervous about the distance more than the time.''',
      );
    });
  });

  group('a day at a time', () {
    CoachBrief write(
      TrainingWeek? w, {
      List<RunSummary> runs = const <RunSummary>[],
      StoredPlan? of,
      DateTime? now,
      UnitSystem unit = UnitSystem.metric,
    }) => CoachBrief.write(
      recentRuns: runs,
      plan: of ?? plan(),
      week: w,
      unit: unit,
      now: now ?? thursday,
    );

    test('two runs on a day can be the session between them', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{2: (SessionKind.easy, 10000)}),
          runs: <RunSummary>[
            ran(day(2, hour: 18), 5000, const Duration(minutes: 30)),
            ran(day(2), 5000, const Duration(minutes: 29)),
          ],
        ),
      );
      expect(
        text,
        contains(
          'They ran 5 km in 29:00 at 5:48 /km and 5 km in 30:00 at 6:00 /km, '
          'which counts as the distance asked for.',
        ),
      );
    });

    test('and one that was the session still is, with a jog beside it', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{2: (SessionKind.easy, 10000)}),
          runs: <RunSummary>[
            ran(day(2, hour: 18), 3000, const Duration(minutes: 20)),
            ran(day(2), 10000, const Duration(minutes: 58)),
          ],
        ),
      );
      expect(text, contains('counts as the distance asked for'));
    });

    test('a week stored before sessions had steps is names and distances', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{
            4: (SessionKind.threshold, 10000),
            6: (SessionKind.long, 14000),
          }, withSteps: false),
        ),
      )!;
      expect(
        text,
        contains('Today, Thursday: Threshold run, 10 km. No run is'),
      );
      expect(text, contains('Saturday: Long run, 14 km.\n'));
    });

    test('with no paces known the reps say how hard instead', () {
      final sessions = week(<int, (SessionKind, double)>{
        4: (SessionKind.threshold, 10000),
        6: (SessionKind.marathonPace, 10000),
        7: (SessionKind.long, 14000),
      }, withSteps: false);
      final text = weekIn(write(weekWithDerivedSteps(sessions, null)))!;
      expect(
        text,
        contains(
          '5 × 1 km, comfortably hard, and 90 seconds of jogging after each, '
          'then',
        ),
      );
      expect(text, contains('then 6 km, steady, then'));
      expect(text, contains('Sunday: Long run, 14 km.\n'));
    });

    test('a time trial says its warm-up is not in the distance', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{6: (SessionKind.timeTrial, 5000)}),
        ),
      );
      expect(
        text,
        contains('with a warm-up first that is not part of the 5 km.'),
      );
    });

    test('a run with no distance set is not judged by its distance', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{2: (SessionKind.easy, 0)}),
          runs: <RunSummary>[ran(day(2), 5000, const Duration(minutes: 30))],
        ),
      )!;
      expect(
        text,
        contains(
          'Tuesday: Easy run, no distance set. They ran 5 km in 30:00 at '
          '6:00 /km.\n',
        ),
      );
      expect(text, isNot(contains('distance only')));
    });

    test(
      'before the first Monday it is the first week, and nothing is late',
      () {
        final text = weekIn(
          write(
            ordinaryWeek,
            of: plan(start: DateTime(2026, 3, 30)),
            runs: threeRuns,
          ),
        )!;
        expect(text, startsWith("The plan's first week, day by day."));
        expect(text, contains('Monday: Easy run, 6 km'));
        for (final not in <String>[
          'Today',
          'logged',
          'They ran',
          'this week',
        ]) {
          expect(text, isNot(contains(not)));
        }
      },
    );

    test('race day is the race and not a day with nothing set', () {
      final text = weekIn(
        write(
          week(<int, (SessionKind, double)>{2: (SessionKind.easy, 5000)}),
          of: plan(of: profile(race: DateTime(2026, 3, 29)), weeks: 4),
        ),
      )!;
      expect(text, contains('Sunday: Race day.'));
      expect(
        text,
        contains(
          'Nothing is set for Monday, Wednesday, Thursday, Friday and '
          'Saturday.',
        ),
      );
    });

    test('a plan that is over has no week to describe', () {
      final brief = write(
        ordinaryWeek,
        of: plan(of: profile(race: DateTime(2026, 3, 22)), weeks: 3),
      );
      expect(weekIn(brief), isNull);
    });

    test(
      'and neither has a runner with no plan, or a week that would not load',
      () {
        expect(weekIn(write(null)), isNull);
        expect(
          weekIn(CoachBrief.write(recentRuns: threeRuns, week: ordinaryWeek)),
          isNull,
        );
      },
    );

    test('a plan with no race has its week too', () {
      final brief = write(
        ordinaryWeek,
        of: plan(of: profile(shape: PlanShapeOf.horizon)),
        runs: threeRuns,
      );
      expect(weekIn(brief), contains('Saturday: Intervals, 8 km. '));
    });

    test('everything is in miles for a runner in miles', () {
      final text = CoachBrief.write(
        recentRuns: threeRuns,
        plan: plan(),
        week: ordinaryWeek,
        lastRunSplits: splitsOf(<int>[368, 362, 359]),
        unit: UnitSystem.imperial,
        now: thursday,
      ).text;
      expect(text, contains('5 × 0.62 mi at 7:'));
      expect(
        text,
        contains(
          'Its splits, each 0.62 mi and given as pace per mile, were 9:52, 9:43 and 9:38.',
        ),
      );
      expect(text, isNot(matches(RegExp(r'\bkm\b'))));
    });
  });

  group('how the last run went', () {
    String lastRun({List<RunSplit> splits = const <RunSplit>[], int? effort}) =>
        CoachBrief.write(
          recentRuns: threeRuns,
          lastRunSplits: splits,
          lastRunEffort: effort,
          now: thursday,
        ).text;

    test('no splits and no effort are not mentioned at all', () {
      expect(lastRun(), isNot(contains('splits')));
      expect(lastRun(), isNot(contains('effort')));
    });

    test('one whole split is not a story, and neither is a broken one', () {
      expect(
        lastRun(splits: splitsOf(<int>[360], last: 400)),
        isNot(contains('splits')),
      );
      expect(
        lastRun(splits: splitsOf(<int>[360, 0])),
        isNot(contains('splits')),
      );
    });

    test('an effort off the scale is dropped', () {
      expect(lastRun(effort: 0), isNot(contains('effort')));
      expect(lastRun(effort: 11), isNot(contains('effort')));
      expect(lastRun(effort: 10), contains('effort at 10 out of 10.'));
    });

    test('a marathon can be looked up by the kilometre', () {
      final text = lastRun(
        splits: splitsOf(<int>[for (var i = 0; i < 42; i++) 300 + i]),
      );
      expect(
        text,
        contains('5:25, 5:26, 5:27, 5:28, 5:29 for numbers 26 to 30;'),
      );
      expect(text, contains('5:40, 5:41 for numbers 41 to 42.'));
    });

    test('and the last on its own is one number', () {
      final text = lastRun(
        splits: splitsOf(<int>[for (var i = 0; i < 11; i++) 300 + i]),
      );
      expect(text, contains('; 5:10 for number 11.'));
    });
  });

  test(
    'a route, a heart rate, calories, notes and a race name change nothing',
    () {
      CoachBrief write({required bool full}) => CoachBrief.write(
        recentRuns: <RunSummary>[
          for (final r in threeRuns)
            RunSummary(
              id: full ? 'run-secret-id' : null,
              startedAt: r.startedAt,
              duration: r.duration,
              distanceMeters: r.distanceMeters,
              avgHr: full ? 151 : null,
              maxHr: full ? 178 : null,
              caloriesEst: full ? 433 : null,
              steps: full ? 6123 : null,
              notes: full ? 'Round the reservoir' : null,
              race: full
                  ? const RunRace(distanceMeters: 5000, name: 'Reservoir 5K')
                  : null,
              points: <RunPoint>[
                if (full)
                  RunPoint(
                    latitude: 51.2345,
                    longitude: -0.1234,
                    accuracyMeters: 5,
                    timestamp: r.startedAt,
                  ),
              ],
            ),
        ],
        plan: plan(),
        week: full
            ? TrainingWeek(
                skeletonIndex: 4,
                sessions: <PlannedSession>[
                  for (final s in ordinaryWeek.sessions)
                    PlannedSession(
                      weekday: s.weekday,
                      kind: s.kind,
                      distanceMeters: s.distanceMeters,
                      steps: s.steps,
                      label: 'Reservoir loop',
                    ),
                ],
              )
            : ordinaryWeek,
        lastRunSplits: <RunSplit>[
          for (var i = 1; i <= 5; i++)
            RunSplit(
              index: i,
              distanceMeters: 1000,
              duration: const Duration(minutes: 6),
              avgHr: full ? 150 + i : null,
            ),
        ],
        now: thursday,
      );
      expect(write(full: true).text, write(full: false).text);
    },
  );

  group('when it is too long', () {
    final intervals = week(<int, (SessionKind, double)>{
      for (var d = 1; d <= 7; d++) d: (SessionKind.interval, 12000),
    });
    final runs = <RunSummary>[
      for (var d = 3; d >= 1; d--) ...<RunSummary>[
        ran(day(d, hour: 18), 6210, const Duration(minutes: 37)),
        ran(day(d), 6180, const Duration(minutes: 36)),
      ],
    ];
    final marathon = splitsOf(<int>[for (var i = 0; i < 42; i++) 300 + i]);

    /// [said] characters of recollection, four turns of it, and a memory of
    /// [remembered].
    CoachBrief write({int said = 0, int remembered = 0}) => CoachBrief.write(
      recentRuns: runs,
      plan: plan(),
      week: intervals,
      lastRunSplits: marathon,
      lastRunEffort: 8,
      rollingSummary: 'A knee complains on hills. ' * (remembered ~/ 27),
      recalled: <CoachTurn>[
        if (said > 0)
          for (var i = 1; i <= 4; i++)
            CoachTurn(
              seq: i,
              conversationId: 'before',
              role: CoachRole.user,
              text: 'memory $i ${'x' * said}',
              at: DateTime(2026, 3, 11),
            ),
      ],
      now: thursday,
    );

    int stepsIn(String text) => 'to warm up'.allMatches(text).length;

    test('seven interval sessions and a marathon of splits fit whole', () {
      final text = write().text;
      expect(text.length, lessThan(maxCoachBriefChars));
      expect(stepsIn(text), 7);
      expect(text, contains('for numbers 41 to 42'));
    });

    test('steps of days gone go first, then the recollections, then the steps '
        'ahead, then the splits, then the end of the memory', () {
      final seen = <(int, int, bool)>[];
      for (var remembered = 0; remembered <= 8100; remembered += 27) {
        final text = write(said: 150, remembered: remembered).text;
        expect(text.length, lessThanOrEqualTo(maxCoachBriefChars));
        // Never dropped: every session, and what was run.
        expect('Intervals, 12 km.'.allMatches(text).length, 7);
        expect('They ran 6.2 km'.allMatches(text).length, 3);
        expect(text, contains('cannot run on Wednesday and Friday'));
        final now = (
          stepsIn(text),
          'they said: memory'.allMatches(text).length,
          text.contains('Its splits'),
        );
        if (seen.isEmpty || seen.last != now) seen.add(now);
      }
      expect(seen, <(int, int, bool)>[
        (7, 4, true),
        (6, 4, true),
        (5, 4, true),
        (5, 3, true),
        (5, 2, true),
        (5, 1, true),
        (5, 0, true),
        (4, 0, true),
        (3, 0, true),
        (2, 0, true),
        (1, 0, true),
        (0, 0, true),
        (0, 0, false),
      ]);
    });

    test('the last steps to go are the last run’s, after today’s', () {
      // Found by length rather than fixed: the first brief left with one.
      final text = <String>[
        for (var r = 0; r <= 8100; r += 27) write(remembered: r).text,
      ].firstWhere((t) => stepsIn(t) == 1);
      final line = text
          .split('\n')
          .singleWhere((l) => l.contains('to warm up'));
      expect(line, startsWith('Wednesday:'));
    });

    test('a memory too long for it ends on a whole sentence', () {
      final text = write(remembered: 9000).text;
      expect(text.length, lessThanOrEqualTo(maxCoachBriefChars));
      expect(text, endsWith('A knee complains on hills.'));
    });

    test('and ours is inside the server’s, which cuts mid-word', () {
      expect(maxCoachBriefChars, lessThan(serverCeiling));
    });
  });

  group('read off the phone', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<PlanRepository> plans(StoredPlan p, TrainingWeek w) async {
      final store = InMemoryPlanStore();
      await store.savePlan(p);
      await store.saveWeek(p, w);
      return PlanRepository(store: store, now: () => thursday);
    }

    test('the week, and the splits and effort of the newest run', () async {
      final editor = RunEditor(db: db);
      final id = await editor.add(
        RunDraft(
          startedAt: day(3),
          duration: const Duration(minutes: 18),
          distanceMeters: 3000,
          rpe: 6,
          avgHr: 150,
        ),
      );
      await db.replaceRunSplits(id, <RunSplitsCompanion>[
        for (var i = 1; i <= 3; i++)
          RunSplitsCompanion.insert(
            runId: id,
            seq: i,
            distanceM: 1000,
            durationS: 360 - i,
            avgHr: const Value(150),
          ),
      ]);
      final runs = await DriftRunRepository(db).fetchRuns();

      final training = await loadBriefTraining(
        plans: await plans(plan(), ordinaryWeek),
        plan: plan(),
        runs: runs,
        editor: editor,
        now: thursday,
      );
      final text = CoachBrief.write(
        recentRuns: runs,
        plan: plan(),
        week: training.week,
        lastRunSplits: training.lastRunSplits,
        lastRunEffort: training.lastRunEffort,
        now: thursday,
      ).text;

      expect(text, contains('were 5:59, 5:58 and 5:57.'));
      expect(text, contains('effort at 6 out of 10'));
      expect(text, contains('Wednesday: Nothing was set. They ran 3 km'));
      expect(text, contains('Saturday: Intervals, 8 km. '));
      expect(text, isNot(contains('150')));
    });

    test('no plan, no runs and no database are all just less to say', () async {
      final training = await loadBriefTraining(
        plans: PlanRepository(store: InMemoryPlanStore()),
        plan: null,
        runs: const <RunSummary>[],
      );
      expect(training.week, isNull);
      expect(training.lastRunSplits, isEmpty);
      expect(training.lastRunEffort, isNull);
    });

    test('a read that fails costs its own part and nothing else', () async {
      final editor = RunEditor(db: db);
      await db.close();
      final training = await loadBriefTraining(
        plans: await plans(plan(), ordinaryWeek),
        plan: plan(),
        runs: <RunSummary>[
          ran(day(3), 3000, const Duration(minutes: 18), id: 'gone'),
        ],
        editor: editor,
        now: thursday,
      );
      expect(training.week, isNotNull);
      expect(training.lastRunSplits, isEmpty);
      expect(training.lastRunEffort, isNull);
      db = AppDatabase(NativeDatabase.memory());
    });

    test('a week that cannot be read is left out', () async {
      final training = await loadBriefTraining(
        plans: PlanRepository(store: _BrokenStore()),
        plan: plan(),
        runs: const <RunSummary>[],
        now: thursday,
      );
      expect(training.week, isNull);
    });
  });
}

class _BrokenStore extends InMemoryPlanStore {
  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) =>
      throw const PlanStoreException('unreadable');
}
