import 'dart:async';
import 'dart:math' show Random;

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
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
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

/// The run at [at] that [splits] add up to.
RunSummary runOf(DateTime at, List<RunSplit> splits) => ran(
  at,
  splits.fold<double>(0, (sum, s) => sum + s.distanceMeters),
  splits.fold<Duration>(Duration.zero, (sum, s) => sum + s.duration),
);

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
They are in week 4 of 12 of a 21 km block. They are 59 days out from the event. This is a build week of about 45 km.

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
          'They ran 5 km in 29:00 at 5:48 /km and 5 km in 30:00 at 6:00 /km. '
          'Their two runs that day come to 10 km, which counts as the '
          'distance asked for.',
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
      expect(
        text,
        contains('One of those on its own counts as the distance asked for.'),
      );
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
      final threeSplits = splitsOf(<int>[368, 362, 359]);
      final text = CoachBrief.write(
        recentRuns: <RunSummary>[runOf(day(3), threeSplits)],
        plan: plan(),
        week: ordinaryWeek,
        lastRunSplits: threeSplits,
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
          // The run those splits are of, or any at all when there are none.
          recentRuns: splits.isEmpty
              ? threeRuns
              : <RunSummary>[runOf(day(3), splits)],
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

  group('the end of the week, with a race in it', () {
    String said(
      DateTime now, {
      Map<int, (SessionKind, double)> days = const <int, (SessionKind, double)>{
        2: (SessionKind.easy, 5000),
      },
      List<RunSummary> also = const <RunSummary>[],
    }) => weekIn(
      CoachBrief.write(
        recentRuns: <RunSummary>[
          ...also,
          ran(day(2), 5000, const Duration(minutes: 30)),
        ],
        plan: plan(of: profile(race: DateTime(2026, 3, 29)), weeks: 4),
        week: week(days),
        now: now,
      ),
    )!;

    test('with nothing else left, what is left is the race', () {
      expect(
        said(day(5)),
        endsWith(
          'They have run 5 km this week, and what is left is the race on '
          'Sunday.',
        ),
      );
    });

    test('with a session left too, both are said', () {
      expect(
        said(
          day(5),
          days: const <int, (SessionKind, double)>{
            2: (SessionKind.easy, 5000),
            6: (SessionKind.easy, 3000),
          },
        ),
        endsWith('and 3 km is still set, as well as the race on Sunday.'),
      );
    });

    test('on the morning of it, it is today', () {
      final text = said(day(7));
      expect(
        text,
        contains('Today, Sunday: Race day. No run is logged for it yet.'),
      );
      expect(text, endsWith('and what is left is the race today.'));
    });

    test('and once it is run nothing is left', () {
      final text = said(
        day(7, hour: 18),
        also: <RunSummary>[ran(day(7), 21300, const Duration(minutes: 105))],
      );
      expect(text, contains('Race day. They ran 21.3 km in 1:45:00'));
      expect(
        text,
        endsWith(
          'They have run 26.3 km this week, and no more running is set.',
        ),
      );
    });
  });

  group('splits that no longer belong to the run', () {
    String after(double meters, Duration time) => CoachBrief.write(
      recentRuns: <RunSummary>[ran(day(3), meters, time)],
      lastRunSplits: splitsOf(<int>[360, 360, 360, 360, 360]),
      now: thursday,
    ).text;

    test('are left out when the distance or the time was corrected', () {
      for (final text in <String>[
        after(4000, const Duration(minutes: 20)),
        after(5000, const Duration(minutes: 25)),
        after(6000, const Duration(minutes: 30)),
      ]) {
        expect(text, isNot(contains('splits')));
      }
    });

    test('and kept through what a recording is out by', () {
      expect(
        after(5060, const Duration(minutes: 30, seconds: 18)),
        contains('Its splits'),
      );
    });
  });

  group('a day against its session', () {
    String thursdayWith(List<RunSummary> runs, {bool nextDays = true}) =>
        weekIn(
          CoachBrief.write(
            recentRuns: runs,
            plan: plan(),
            week: week(<int, (SessionKind, double)>{
              4: (SessionKind.threshold, 10000),
              if (nextDays) 7: (SessionKind.long, 14000),
            }),
            now: thursday,
          ),
        )!;

    test('two runs say what they were added up to', () {
      expect(
        thursdayWith(<RunSummary>[
          ran(day(4, hour: 8), 5000, const Duration(minutes: 30)),
          ran(day(4), 5000, const Duration(minutes: 30)),
        ]),
        contains(
          'They ran 5 km in 30:00 at 6:00 /km and 5 km in 30:00 at 6:00 /km. '
          'Their two runs that day come to 10 km, which counts as the '
          'distance asked for.',
        ),
      );
    });

    test('a short run today is the day so far and not the end of it', () {
      final short = <RunSummary>[
        ran(day(4), 2000, const Duration(minutes: 12)),
      ];
      final text = thursdayWith(short);
      expect(
        text,
        contains(
          "They ran 2 km in 12:00 at 6:00 /km. That is 2 km of today's 10 km "
          'so far.',
        ),
      );
      expect(text, isNot(contains('off the distance')));
      expect(text, endsWith('and 14 km is still set after today.'));
      expect(
        thursdayWith(short, nextDays: false),
        endsWith('and no more running is set after today.'),
      );
    });
  });

  for (final unit in UnitSystem.values) {
    test('totals are the runs added up as printed, ${unit.name}', () {
      final random = Random(7);
      final suffix = unit.distanceSuffix;
      for (var i = 0; i < 1000; i++) {
        final text = CoachBrief.write(
          recentRuns: <RunSummary>[
            for (var d = 4; d >= 1; d--)
              ran(
                day(d),
                1000 + random.nextInt(15000).toDouble(),
                const Duration(minutes: 40),
              ),
          ],
          plan: plan(),
          week: ordinaryWeek,
          unit: unit,
          now: thursday,
        ).text;
        final printed = <double>[
          for (final m in RegExp('They ran ([0-9.]+) $suffix').allMatches(text))
            double.parse(m[1]!),
        ];
        expect(printed, hasLength(4));
        final sum = printed.reduce((a, b) => a + b);
        for (final total in <RegExp>[
          RegExp('They have run ([0-9.]+) $suffix this week'),
          RegExp('4 times, ([0-9.]+) $suffix in total'),
        ]) {
          expect(
            double.parse(total.firstMatch(text)![1]!),
            closeTo(sum, 0.001),
            reason: text,
          );
        }
      }
    });
  }

  test('the past seven days are calendar days', () {
    final text = CoachBrief.write(
      recentRuns: <RunSummary>[
        // Six days back, and then 7 days and 23 hours.
        ran(DateTime(2026, 3, 20, 7), 5000, const Duration(minutes: 30)),
        ran(DateTime(2026, 3, 18, 10), 8000, const Duration(minutes: 48)),
      ],
      now: thursday,
    ).text;
    expect(text, contains('they have run 1 time, 5 km in total'));
  });

  test('a race says so, with its official time, in the week and as the last '
      'run', () {
    final race = RunSummary(
      startedAt: DateTime(2026, 3, 24, 9),
      duration: const Duration(minutes: 25, seconds: 30),
      distanceMeters: 5080,
      race: const RunRace(
        distanceMeters: 5000,
        officialTime: Duration(minutes: 24, seconds: 50),
        name: 'Reservoir 5K',
      ),
    );
    final text = CoachBrief.write(
      recentRuns: <RunSummary>[race],
      plan: plan(),
      week: ordinaryWeek,
      now: thursday,
    ).text;
    expect(text, contains('5.1 km at 5:01 /km (a race, official time 24:50).'));
    expect(
      text,
      contains('5.1 km in 25:30 at 5:01 /km (a race, official time 24:50)'),
    );
    expect(text, isNot(contains('Reservoir')));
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
                  : const RunRace(distanceMeters: 5000),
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
    final marathon = splitsOf(<int>[for (var i = 0; i < 42; i++) 300 + i]);
    final runs = <RunSummary>[
      runOf(day(3, hour: 19), marathon),
      for (var d = 3; d >= 1; d--) ...<RunSummary>[
        ran(day(d, hour: 18), 6210, const Duration(minutes: 37)),
        ran(day(d), 6180, const Duration(minutes: 36)),
      ],
    ];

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

    test('and never inside a number', () {
      CoachBrief remembering(String memory) => CoachBrief.write(
        recentRuns: runs,
        profile: profile(),
        rollingSummary: memory,
        now: thursday,
      );
      final room = maxCoachBriefChars - remembering('x').text.length + 1;
      const end = 'It hurts after 12.';
      // Laid out so the room runs out exactly after "12.".
      final before = '${'a' * (room - end.length - 2)}. ';
      expect(
        remembering('$before${end}5 km and then it eases.').text,
        endsWith('aaa.'),
      );
    });

    test('a label the runner typed is cut to sixty, and then it all fits', () {
      String labelled(String label) => CoachBrief.write(
        recentRuns: runs,
        plan: plan(
          of: RunnerProfile(
            currentWeeklyMeters: 20000,
            longestRecentMeters: 8000,
            daysPerWeek: 7,
            availableWeekdays: const <int>{1, 2, 4, 6, 7},
            commitments: <PlanCommitment>[
              for (var d = 1; d <= 7; d++)
                PlanCommitment(weekday: d, distanceMeters: 5000, label: label),
            ],
            timeTrialDistanceMeters: 5000,
            timeTrialDuration: const Duration(minutes: 22),
          ),
        ),
        week: intervals,
        lastRunSplits: marathon,
        lastRunEffort: 8,
        rollingSummary: 'A knee complains on hills. ' * 300,
        recalled: <CoachTurn>[
          CoachTurn(
            conversationId: 'before',
            seq: 1,
            role: CoachRole.user,
            text: 'x' * 9000,
            at: DateTime(2026, 3, 11),
          ),
        ],
        unit: UnitSystem.imperial,
        now: thursday,
      ).text;
      for (final label in <String>[
        'x' * 8000,
        'club run ' * 900,
        '😀' * 4000,
      ]) {
        expect(labelled(label).length, lessThanOrEqualTo(maxCoachBriefChars));
      }
      expect(
        labelled('club run ' * 900),
        contains('including ${'club run ' * 6}club of 3.1 mi on Mondays'),
      );
      expect(labelled('parkrun'), contains('including parkrun of 3.1 mi'));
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

    // Heart rate is not the coach's yet: it waits on D8 and R1.
    test('what the live workout measured changes no word of it', () async {
      final editor = RunEditor(db: db);
      final id = await editor.add(
        RunDraft(
          startedAt: day(3),
          duration: const Duration(minutes: 12),
          distanceMeters: 2000,
        ),
      );
      await db.replaceRunSplits(id, <RunSplitsCompanion>[
        for (var i = 1; i <= 2; i++)
          RunSplitsCompanion.insert(
            runId: id,
            seq: i,
            distanceM: 1000,
            durationS: 360 - i,
          ),
      ]);
      Future<String> brief() async {
        final runs = await DriftRunRepository(db).fetchRuns();
        final training = await loadBriefTraining(
          plans: PlanRepository(store: InMemoryPlanStore()),
          plan: null,
          runs: runs,
          editor: editor,
          now: thursday,
        );
        return CoachBrief.write(
          recentRuns: runs,
          plan: null,
          week: training.week,
          lastRunSplits: training.lastRunSplits,
          lastRunEffort: training.lastRunEffort,
          now: thursday,
        ).text;
      }

      final before = await brief();
      await db.recordRunHeart(
        runId: id,
        averageBpm: 163,
        maximumBpm: 184,
        activeKilocalories: 391,
        splitBpm: const <int, int>{1: 171, 2: 172},
      );
      final run = (await DriftRunRepository(db).fetchRuns()).single;
      expect(run.heart, isNotNull);
      expect(await brief(), before);
    });

    test('the splits are read without the route', () async {
      final editor = _NoRouteEditor(db: db);
      final id = await editor.add(
        RunDraft(
          startedAt: day(3),
          duration: const Duration(minutes: 12),
          distanceMeters: 2000,
        ),
      );
      await db.replaceRunSplits(id, <RunSplitsCompanion>[
        for (var i = 1; i <= 2; i++)
          RunSplitsCompanion.insert(
            runId: id,
            seq: i,
            distanceM: 1000,
            durationS: 360 - i,
          ),
      ]);
      final training = await loadBriefTraining(
        plans: PlanRepository(store: InMemoryPlanStore()),
        plan: null,
        runs: await DriftRunRepository(db).fetchRuns(),
        editor: editor,
        now: thursday,
      );
      expect(
        <int>[for (final s in training.lastRunSplits) s.duration.inSeconds],
        <int>[359, 358],
      );
    });

    // `testWidgets` for its clock: nothing below waits for real.
    group('a week that is slow to come', () {
      BriefTraining? Function() asking(PlanStore store) {
        BriefTraining? sent;
        unawaited(
          loadBriefTraining(
            plans: PlanRepository(store: store, now: () => thursday),
            plan: plan(),
            runs: const <RunSummary>[],
            now: thursday,
          ).then((t) => sent = t),
        );
        return () => sent;
      }

      const almost = Duration(milliseconds: 1);

      testWidgets('is waited for, and used if it makes it', (tester) async {
        final store = _SlowStore();
        final sent = asking(store);
        await tester.pump(briefWeekTimeout - almost);
        expect(sent(), isNull);
        store.answer.complete(ordinaryWeek);
        await tester.pump();
        expect(sent()!.week, same(ordinaryWeek));
      });

      testWidgets('is left out when it never comes', (tester) async {
        final sent = asking(_SlowStore());
        await tester.pump(briefWeekTimeout);
        expect(sent(), isNotNull, reason: 'the question is still held');
        expect(sent()!.week, isNull);
      });

      testWidgets('and is still finished, and saved, behind the question', (
        tester,
      ) async {
        final store = _SlowStore();
        final sent = asking(store);
        await tester.pump(briefWeekTimeout);
        expect(sent(), isNotNull, reason: 'the question is still held');
        expect(store.saved, 0);
        store.answer.complete(null);
        await tester.pump();
        expect(store.saved, 1);
        expect(sent()!.week, isNull);
      });

      testWidgets('and fails quietly if it fails after that', (tester) async {
        final store = _SlowStore();
        final sent = asking(store);
        await tester.pump(briefWeekTimeout);
        expect(sent(), isNotNull, reason: 'the question is still held');
        store.answer.completeError(const PlanStoreException('too late'));
        await tester.pump();
        // An error nobody caught would fail the test here.
        expect(tester.takeException(), isNull);
        expect(sent()!.week, isNull);
      });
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

class _NoRouteEditor extends RunEditor {
  _NoRouteEditor({required super.db});

  @override
  Future<RunSummary?> runDetail(String runId) =>
      throw StateError('the brief has no use for a route');
}

/// Answers for a week when told to, and counts the weeks saved.
class _SlowStore extends InMemoryPlanStore {
  final Completer<TrainingWeek?> answer = Completer<TrainingWeek?>();
  int saved = 0;

  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) =>
      answer.future;

  @override
  Future<void> saveWeek(
    StoredPlan plan,
    TrainingWeek week, {
    bool built = false,
  }) async => saved++;
}

class _BrokenStore extends InMemoryPlanStore {
  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) =>
      throw const PlanStoreException('unreadable');
}
