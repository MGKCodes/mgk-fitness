import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_lookup_answers.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/profile/domain/runner_stats.dart';
import 'package:mgk_run/src/features/recording/domain/best_effort.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

/// What each lookup is answered with, word for word.
///
/// A Thursday, in week 4 of a 12 week plan that started on Monday 2 March.
final DateTime today = DateTime(2026, 3, 26, 9);

RunnerProfile profile({DateTime? race}) => RunnerProfile(
  goalDistanceMeters: 21097.5,
  eventDate: race ?? DateTime(2026, 5, 24),
  currentWeeklyMeters: 38000,
  longestRecentMeters: 14000,
  daysPerWeek: 5,
  availableWeekdays: const <int>{1, 2, 4, 6, 7},
  timeTrialDistanceMeters: 5000,
  timeTrialDuration: const Duration(minutes: 22),
);

StoredPlan plan({RunnerProfile? of, int weeks = 12}) => StoredPlan(
  id: 'plan',
  profile: of ?? profile(),
  startDate: DateTime(2026, 3, 2),
  skeleton: PlanSkeleton(
    weeks: <SkeletonWeek>[
      for (var i = 1; i <= weeks; i++)
        SkeletonWeek(
          index: i,
          phase: Phase.build,
          volumeMeters: 40000,
          longRunMeters: 14000,
          isDeload: i == 3,
        ),
    ],
  ),
);

TrainingWeek week(int index, Map<int, (SessionKind, double)> days) =>
    weekWithDerivedSteps(
      TrainingWeek(
        skeletonIndex: index,
        sessions: <PlannedSession>[
          for (final MapEntry(key: d, value: (kind, meters)) in days.entries)
            PlannedSession(weekday: d, kind: kind, distanceMeters: meters),
        ],
      ),
      pacesFor(profile()),
    );

TrainingWeek ordinary(int index) => week(index, <int, (SessionKind, double)>{
  1: (SessionKind.easy, 6000),
  2: (SessionKind.threshold, 10000),
  4: (SessionKind.easy, 7000),
  5: (SessionKind.strength, 0),
  7: (SessionKind.long, 14000),
});

RunSummary ran(
  DateTime at,
  double meters,
  Duration duration, {
  List<BestEffort> bests = const <BestEffort>[],
  RunRace? race,
  String? id,
}) => RunSummary(
  id: id,
  startedAt: at,
  duration: duration,
  distanceMeters: meters,
  bestEfforts: bests,
  race: race,
);

List<RunSplit> splits(List<int> seconds) => <RunSplit>[
  for (final (i, s) in seconds.indexed)
    RunSplit(
      index: i + 1,
      distanceMeters: 1000,
      duration: Duration(seconds: s),
    ),
];

/// [count] days in a row up to and including [last], a 10 km run on each.
List<RunSummary> daily(DateTime last, int count) => <RunSummary>[
  for (var i = 0; i < count; i++)
    ran(
      addDays(last, -i).add(const Duration(hours: 7)),
      10000,
      const Duration(minutes: 55),
      id: 'run-$i',
    ),
];

void main() {
  final tuesday = DateTime(2026, 3, 24);

  group('get_run', () {
    String answer(
      DateTime date,
      List<RunAsAsked> ran, {
      StoredPlan? of,
      TrainingWeek? sessions,
      bool noWeek = false,
      bool planUnread = false,
      UnitSystem unit = UnitSystem.metric,
    }) => dayAnswer(
      date: date,
      ran: ran,
      today: today,
      plan: of ?? plan(),
      week: noWeek ? null : sessions ?? ordinary(4),
      planUnread: planUnread,
      unit: unit,
    );

    test('one run, with its splits, its effort and its session', () {
      expect(
        answer(tuesday, <RunAsAsked>[
          RunAsAsked(
            ran(
              tuesday.add(const Duration(hours: 7)),
              5000,
              const Duration(seconds: 1500),
            ),
            splits: splits(<int>[310, 305, 300, 295, 290]),
            effort: 6,
          ),
        ]),
        '''
On Tuesday 24 March they ran 5 km in 25:00 at 5:00 /km. Its splits, each 1 km and given as pace per kilometre, were 5:10, 5:05, 5:00, 4:55 and 4:50. They put the effort at 6 out of 10.
The session set for that day: Threshold run, 10 km. 2.5 km easy to warm up, then 5 × 1 km at 4:34 to 4:44 /km, and 90 seconds of jogging after each, then 1.5 km easy to cool down. That is off the distance asked for. A run is checked against its session by distance only. Whether they ran the steps as set is not known, so ask.''',
      );
    });

    test('two runs, each with its own', () {
      expect(
        answer(tuesday, <RunAsAsked>[
          RunAsAsked(
            ran(
              tuesday.add(const Duration(hours: 7)),
              2000,
              const Duration(minutes: 10),
            ),
            splits: splits(<int>[299, 301]),
          ),
          RunAsAsked(
            ran(
              tuesday.add(const Duration(hours: 18)),
              8000,
              const Duration(minutes: 44),
            ),
            effort: 7,
          ),
        ]),
        '''
On Tuesday 24 March they ran twice.
Run 1 was 2 km in 10:00 at 5:00 /km. Its splits, each 1 km and given as pace per kilometre, were 4:59 and 5:01.
Run 2 was 8 km in 44:00 at 5:30 /km. They put the effort at 7 out of 10.
The session set for that day: Threshold run, 10 km. 2.5 km easy to warm up, then 5 × 1 km at 4:34 to 4:44 /km, and 90 seconds of jogging after each, then 1.5 km easy to cool down. Their two runs that day come to 10 km, which counts as the distance asked for. A run is checked against its session by distance only. Whether they ran the steps as set is not known, so ask.''',
      );
    });

    test('a race, with the official time beside the phone\'s', () {
      RunAsAsked raced(Duration? official) => RunAsAsked(
        ran(
          tuesday.add(const Duration(hours: 9)),
          5080,
          const Duration(minutes: 25, seconds: 30),
          race: RunRace(
            distanceMeters: 5000,
            officialTime: official,
            name: 'Secretplace Dash',
          ),
        ),
      );
      String first(Duration? official) =>
          answer(tuesday, <RunAsAsked>[raced(official)]).split('\n').first;
      expect(
        first(const Duration(minutes: 24, seconds: 50)),
        'On Tuesday 24 March they ran 5.1 km in 25:30 at 5:01 /km (a race, '
        'official time 24:50).',
      );
      expect(first(null), endsWith('at 5:01 /km (a race).'));
      // And in a week, beside a verdict.
      expect(
        weekAnswer(
          number: 4,
          plan: plan(),
          runs: <RunSummary>[
            raced(const Duration(minutes: 24, seconds: 50)).run,
          ],
          today: today,
          sessions: ordinary(4),
        ),
        contains(
          'They ran 5.1 km in 25:30 at 5:01 /km (a race, official time 24:50), '
          'which is off the distance asked for.',
        ),
      );
    });

    test('a rhythm\'s last time round is not told as what was set', () {
      final rhythm = plan(
        of: const RunnerProfile(
          currentWeeklyMeters: 20000,
          longestRecentMeters: 8000,
          daysPerWeek: 3,
          availableWeekdays: <int>{2, 4, 6},
          commitments: <PlanCommitment>[
            PlanCommitment(weekday: 6, distanceMeters: 5000),
          ],
        ),
        weeks: 2,
      );
      const none = <RunAsAsked>[];
      // Two weeks to a cycle, and this one began on Monday 16 March.
      expect(
        answer(DateTime(2026, 3, 12), none, of: rhythm, sessions: ordinary(2)),
        'They did not run on Thursday 12 March.\n'
        'Their plan comes round again, and what was set for that day is no '
        'longer kept.',
      );
      expect(
        answer(DateTime(2026, 3, 16), none, of: rhythm, sessions: ordinary(1)),
        contains('The session set for that day: Easy run, 6 km'),
      );
    });

    test('a day the phone thinks is still to come', () {
      final friday = DateTime(2026, 3, 27);
      expect(
        answer(friday, const <RunAsAsked>[]),
        'Nothing is recorded on this phone for that date.',
      );
      expect(
        answer(friday, <RunAsAsked>[
          RunAsAsked(ran(friday, 5000, const Duration(minutes: 25))),
        ]),
        'On Friday 27 March they ran 5 km in 25:00 at 5:00 /km.',
      );
    });

    test('splits are in miles for a runner in miles', () {
      expect(
        answer(tuesday, <RunAsAsked>[
          RunAsAsked(
            ran(tuesday, 2000, const Duration(minutes: 10)),
            splits: splits(<int>[298, 302]),
          ),
        ], unit: UnitSystem.imperial),
        startsWith(
          'On Tuesday 24 March they ran 1.2 mi in 10:00 at 8:03 /mi. Its '
          'splits, each 0.62 mi and given as pace per mile, were 8:00 and '
          '8:06.',
        ),
      );
    });

    test('splits a correction has left behind are not given', () {
      final text = answer(tuesday, <RunAsAsked>[
        RunAsAsked(
          ran(tuesday, 4000, const Duration(minutes: 20)),
          splits: splits(<int>[310, 305, 300, 295, 290]),
        ),
      ]);
      expect(text, isNot(contains('splits')));
    });

    test('in miles', () {
      expect(
        answer(
          tuesday,
          <RunAsAsked>[
            RunAsAsked(ran(tuesday, 16093.44, const Duration(minutes: 90))),
          ],
          sessions: week(4, <int, (SessionKind, double)>{
            2: (SessionKind.easy, 16000),
          }),
          unit: UnitSystem.imperial,
        ),
        startsWith(
          'On Tuesday 24 March they ran 10 mi in 1:30:00 at 9:00 /mi.',
        ),
      );
    });

    test('no run is an answer, and so is a day with nothing set', () {
      expect(
        answer(DateTime(2026, 3, 25), const <RunAsAsked>[]),
        'They did not run on Wednesday 25 March.\n'
        'Nothing was set for that day.',
      );
      expect(
        answer(DateTime(2026, 3, 23), const <RunAsAsked>[]),
        'They did not run on Monday 23 March.\n'
        'The session set for that day: Easy run, 6 km at 5:47 to 6:15 /km.',
      );
    });

    test('today is not over', () {
      expect(
        answer(today, const <RunAsAsked>[]),
        'They have not run yet today, Thursday 26 March.\n'
        'The session set for today: Easy run, 7 km at 5:47 to 6:15 /km.',
      );
      expect(
        answer(today, <RunAsAsked>[
          RunAsAsked(ran(today, 3000, const Duration(minutes: 18))),
        ]),
        allOf(
          startsWith('Today, Thursday 26 March, they ran 3 km in 18:00'),
          contains("That is 3 km of today's 7 km so far."),
        ),
      );
    });

    test('a strength day, and race day', () {
      expect(
        dayAnswer(
          date: DateTime(2026, 3, 20),
          ran: const <RunAsAsked>[],
          today: today,
          plan: plan(),
          week: ordinary(3),
        ),
        endsWith('Strength was set for that day, and no run.'),
      );
      final raced = plan(of: profile(race: DateTime(2026, 3, 22)), weeks: 3);
      expect(
        dayAnswer(
          date: DateTime(2026, 3, 22),
          ran: const <RunAsAsked>[],
          today: today,
          plan: raced,
          week: ordinary(3),
        ),
        endsWith('It was race day in their plan.'),
      );
    });

    test('what was set is only said when it is known', () {
      String last(String text) => text.split('\n').last;
      const none = <RunAsAsked>[];
      expect(
        last(answer(DateTime(2026, 2, 24), none, noWeek: true)),
        'Their current plan had not started by then.',
      );
      expect(
        last(answer(tuesday, none, of: plan(weeks: 3), noWeek: true)),
        'Their plan was over by then.',
      );
      expect(
        last(answer(tuesday, none, noWeek: true)),
        'What was set for the day is not on the phone.',
      );
      expect(
        last(answer(tuesday, none, planUnread: true)),
        'What was set for the day could not be read.',
      );
      expect(
        dayAnswer(date: tuesday, ran: none, today: today),
        'They did not run on Tuesday 24 March.',
      );
    });

    test('another year says which', () {
      expect(
        dayAnswer(
          date: DateTime(2025, 12, 25),
          ran: const <RunAsAsked>[],
          today: today,
        ),
        'They did not run on Thursday 25 December 2025.',
      );
    });
  });

  group('list_runs', () {
    String answer(
      DateTime from,
      DateTime to,
      List<RunSummary> runs, {
      Map<String, int> efforts = const <String, int>{},
    }) => rangeAnswer(
      from: from,
      to: to,
      runs: runs,
      today: today,
      efforts: efforts,
    );

    test('a short range is a run at a time', () {
      expect(
        answer(
          DateTime(2026, 3, 16),
          DateTime(2026, 3, 22),
          <RunSummary>[
            ran(DateTime(2026, 3, 23), 9000, const Duration(minutes: 50)),
            ran(
              DateTime(2026, 3, 22, 23, 59),
              14000,
              const Duration(minutes: 84),
              id: 'long',
            ),
            ran(
              DateTime(2026, 3, 18, 7),
              6000,
              const Duration(minutes: 33),
              id: 'easy',
            ),
            ran(DateTime(2026, 3, 16), 5100, const Duration(minutes: 30)),
            ran(DateTime(2026, 3, 15, 22), 8000, const Duration(minutes: 50)),
          ],
          efforts: const <String, int>{'easy': 3, 'long': 7},
        ),
        '''
From Monday 16 to Sunday 22 March they ran 3 times, 25.1 km in all.
Monday 16 March: 5.1 km in 30:00 at 5:53 /km.
Wednesday 18 March: 6 km in 33:00 at 5:30 /km. They put the effort at 3 out of 10.
Sunday 22 March: 14 km in 1:24:00 at 6:00 /km. They put the effort at 7 out of 10.''',
      );
    });

    test('a race is one here too, and once is not "in all"', () {
      final day = DateTime(2026, 3, 22);
      expect(
        answer(
          DateTime(2026, 3, 16),
          day,
          <RunSummary>[
            ran(
              day,
              5080,
              const Duration(minutes: 25, seconds: 30),
              id: 'race',
              race: const RunRace(
                distanceMeters: 5000,
                officialTime: Duration(minutes: 24, seconds: 50),
                name: 'Secretplace Dash',
              ),
            ),
          ],
          efforts: const <String, int>{'race': 9},
        ),
        '''
From Monday 16 to Sunday 22 March they ran once, 5.1 km.
Sunday 22 March: 5.1 km in 25:30 at 5:01 /km (a race, official time 24:50). They put the effort at 9 out of 10.''',
      );
    });

    test('a range past the phone\'s own today', () {
      final run = ran(tuesday, 5000, const Duration(minutes: 25));
      expect(
        answer(DateTime(2026, 3, 23), DateTime(2026, 3, 29), <RunSummary>[run]),
        startsWith('From Monday 23 to Sunday 29 March they ran once, 5 km.'),
      );
      expect(
        answer(DateTime(2026, 3, 27), DateTime(2026, 3, 29), <RunSummary>[run]),
        'Nothing is recorded on this phone from Friday 27 to Sunday 29 March.',
      );
      expect(
        answer(DateTime(2026, 3, 2), DateTime(2026, 4, 5), <RunSummary>[run]),
        endsWith('30 March to 5 April: nothing recorded.'),
      );
    });

    test('a long one is by the week, cut at its own ends', () {
      expect(
        answer(DateTime(2026, 2, 18), DateTime(2026, 3, 24), <RunSummary>[
          ran(DateTime(2026, 3, 24, 7), 8000, const Duration(minutes: 45)),
          ran(DateTime(2026, 3, 10, 7), 12000, const Duration(minutes: 70)),
          ran(DateTime(2026, 3, 9, 7), 5000, const Duration(minutes: 30)),
          ran(DateTime(2026, 2, 28, 7), 7000, const Duration(minutes: 40)),
          ran(DateTime(2026, 2, 17, 7), 9000, const Duration(minutes: 50)),
        ]),
        '''
From Wednesday 18 February to Tuesday 24 March they ran 4 times, 32 km in all. By the week, Monday to Sunday:
18 to 22 February: no runs.
23 February to 1 March: 1 run, of 7 km.
2 to 8 March: no runs.
9 to 15 March: 2 runs, 17 km in all, the longest 12 km.
16 to 22 March: no runs.
23 to 24 March: 1 run, of 8 km.''',
      );
    });

    test('28 days are listed and 29 are not', () {
      final end = DateTime(2026, 3, 25);
      final runs = daily(end, 40);
      final listed = answer(
        addDays(end, -27),
        end,
        runs,
        efforts: <String, int>{for (var i = 0; i < 40; i++) 'run-$i': 10},
      );
      expect('out of 10'.allMatches(listed), hasLength(28));
      expect(listed, isNot(contains('By the week')));
      expect('\n'.allMatches(listed), hasLength(28));
      expect(answer(addDays(end, -28), end, runs), contains('By the week'));
    });

    test('a short range too full to list is by the week as well', () {
      final end = DateTime(2026, 3, 25);
      final text = answer(addDays(end, -27), end, <RunSummary>[
        for (var i = 0; i < 4; i++) ...daily(end, 28),
      ]);
      expect(text, contains('By the week'));
      expect(text, contains('they ran 112 times, 1120 km in all.'));
    });

    test('93 days of running every day fits, whole', () {
      final end = DateTime(2026, 3, 25);
      final text = answer(
        addDays(end, -92),
        end,
        daily(end, 93),
        efforts: const <String, int>{'run-0': 9},
      );
      expect(text, isNot(contains('effort')));
      expect(text.length, lessThan(maxLookupAnswerChars));
      expect(text, contains('they ran 93 times, 930 km in all.'));
      expect(
        text,
        endsWith('23 to 25 March: 3 runs, 30 km in all, the longest 10 km.'),
      );
      expect(text, contains('29 December 2025 to 4 January 2026: 7 runs'));
    });

    test('none is an answer', () {
      expect(
        answer(
          DateTime(2026, 3, 16),
          DateTime(2026, 3, 22),
          const <RunSummary>[],
        ),
        'From Monday 16 to Sunday 22 March they did not run.',
      );
      expect(
        answer(tuesday, tuesday, const <RunSummary>[]),
        'On Tuesday 24 March they did not run.',
      );
    });
  });

  group('get_week', () {
    final runs = <RunSummary>[
      ran(DateTime(2026, 3, 24, 7), 10000, const Duration(minutes: 54)),
      ran(DateTime(2026, 3, 22, 8), 14000, const Duration(minutes: 84)),
      ran(DateTime(2026, 3, 18, 7), 5000, const Duration(minutes: 30)),
      ran(DateTime(2026, 3, 16, 7), 4000, const Duration(minutes: 24)),
    ];
    String answer(int number, {TrainingWeek? sessions, StoredPlan? of}) =>
        weekAnswer(
          number: number,
          plan: of ?? plan(),
          runs: runs,
          today: today,
          sessions: sessions,
        );

    test('one that is over', () {
      expect(answer(3, sessions: ordinary(3)), '''
Week 3 of 12 of their plan, Monday 16 to Sunday 22 March. It was a deload week of about 40 km. Day by day. A run is checked against its session by distance only. Whether they ran the steps as set is not known, so ask.
Monday: Easy run, 6 km at 5:47 to 6:15 /km. They ran 4 km in 24:00 at 6:00 /km, which is off the distance asked for.
Tuesday: Threshold run, 10 km. 2.5 km easy to warm up, then 5 × 1 km at 4:34 to 4:44 /km, and 90 seconds of jogging after each, then 1.5 km easy to cool down. No run is logged for it.
Wednesday: Nothing was set. They ran 5 km in 30:00 at 6:00 /km.
Thursday: Easy run, 7 km at 5:47 to 6:15 /km. No run is logged for it.
Friday: Strength.
Sunday: Long run, 14 km at 5:47 to 6:15 /km. They ran 14 km in 1:24:00 at 6:00 /km, which counts as the distance asked for.
Nothing is set for Saturday.
They ran 23 km that week, and 37 km was set in all.''');
    });

    test('this one, as the brief has it', () {
      final text = answer(4, sessions: ordinary(4));
      expect(
        text,
        startsWith(
          'Week 4 of 12 of their plan, Monday 23 to Sunday 29 March, which is '
          'this week. It is a build week of about 40 km. Day by day.',
        ),
      );
      expect(text, contains('Today, Thursday: Easy run, 7 km'));
      expect(
        text,
        endsWith('They have run 10 km this week, and 21 km is still set.'),
      );
    });

    test('one to come, written and not yet written', () {
      final text = answer(5, sessions: ordinary(5));
      expect(text, contains('Monday 30 March to Sunday 5 April. It is a'));
      expect(text, isNot(contains('No run')));
      expect(text, isNot(contains('They ran')));
      expect(text, endsWith('37 km is set in all.'));
      expect(
        answer(9),
        'Week 9 of 12 of their plan, Monday 27 April to Sunday 3 May. It is a '
        'build week of about 40 km. Its long run is about 14 km. Its sessions '
        'have not been written yet.',
      );
    });

    test('one that is over and was never on this phone', () {
      expect(
        answer(3),
        'Week 3 of 12 of their plan, Monday 16 to Sunday 22 March. It was a '
        'deload week of about 40 km. Its sessions are not on the phone. They '
        'ran 3 times in it, 23 km in all.',
      );
    });

    test('the week of the race', () {
      final raced = plan(of: profile(race: DateTime(2026, 3, 22)), weeks: 3);
      expect(
        answer(3, sessions: ordinary(3), of: raced),
        allOf(
          contains('Sunday: Race day. They ran 14 km in 1:24:00 at 6:00 /km.'),
          endsWith('and 23 km was set, as well as the race.'),
        ),
      );
    });

    test('one the plan does not have, and no plan', () {
      expect(answer(14), 'The plan has no week 14. It is 12 weeks long.');
      expect(
        weekAnswer(number: 5, plan: null, runs: runs, today: today),
        'They have no plan at the moment, so there is no week 5.',
      );
    });

    test('a plan that has not started counts from its own first Monday', () {
      expect(
        weekAnswer(
          number: 1,
          plan: plan(),
          runs: const <RunSummary>[],
          today: DateTime(2026, 2, 26),
          sessions: ordinary(1),
        ),
        startsWith(
          'Week 1 of 12 of their plan, Monday 2 to Sunday 8 March. It is a',
        ),
      );
    });

    test('too much of it to fit goes without its steps, and ends whole', () {
      final text = weekAnswer(
        number: 3,
        plan: plan(),
        runs: <RunSummary>[
          for (var day = 16; day <= 22; day++)
            for (var i = 0; i < 16; i++)
              ran(
                DateTime(2026, 3, day, 7 + i),
                5100,
                const Duration(minutes: 31),
              ),
        ],
        today: today,
        sessions: ordinary(3),
      );
      expect(text.length, lessThanOrEqualTo(maxLookupAnswerChars));
      expect(text, isNot(contains('to warm up')));
      expect(text, endsWith('.'));
    });
  });

  group('get_records', () {
    BestEffort best(double meters, int minutes) => BestEffort(
      distanceMeters: meters,
      duration: Duration(minutes: minutes),
    );

    test('the bests, as You works them out', () {
      final stats = RunnerStats.from(<RunSummary>[
        ran(
          DateTime(2026, 3, 1),
          10400,
          const Duration(minutes: 52),
          bests: <BestEffort>[best(5000, 24), best(10000, 50)],
        ),
        // A race counts as its own time (ADR-0049).
        ran(
          DateTime(2026, 2, 1),
          21400,
          const Duration(minutes: 112),
          bests: <BestEffort>[best(5000, 25), best(21097.5, 109)],
          race: const RunRace(
            distanceMeters: 21097.5,
            officialTime: Duration(minutes: 111),
          ),
        ),
      ], now: today);
      expect(
        recordsAnswer(stats),
        'Their best times so far: 5K in 24:00, 10K in 50:00 and half marathon '
        'in 1:51:00. Each is the quickest unbroken stretch of that distance '
        'inside a run, except in a race, which counts as its own time. They '
        'have no time yet for the marathon. Their longest run is 21.4 km. '
        'Their fastest average pace over a whole run is 5:00 /km.',
      );
    });

    test('a long run with no trace explains the gap', () {
      final stats = RunnerStats.from(<RunSummary>[
        ran(DateTime(2026, 3, 1), 12000, const Duration(minutes: 66)),
      ], now: today);
      expect(
        recordsAnswer(stats, unit: UnitSystem.imperial),
        'They have no time yet for the 5K, 10K, half marathon or marathon. '
        'Some of their longer runs count towards none of these, because the '
        'phone did not follow them from start to finish. Their longest run is '
        '7.5 mi. Their fastest average pace over a whole run is 8:51 /mi.',
      );
    });

    test('two runs at the same best is one best', () {
      final stats = RunnerStats.from(<RunSummary>[
        for (final day in <int>[1, 8])
          ran(
            DateTime(2026, 3, day),
            5000,
            const Duration(minutes: 25),
            bests: <BestEffort>[best(5000, 25)],
          ),
      ], now: today);
      final text = recordsAnswer(stats);
      expect(text, startsWith('Their best time so far: 5K in 25:00. It is'));
      expect('25:00'.allMatches(text), hasLength(1));
    });

    test('nobody has bests before a run', () {
      expect(
        recordsAnswer(RunnerStats.empty),
        'They have not logged any runs, so none yet.',
      );
    });
  });
}
