import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/figure_check.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/run_note.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_prose.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/health/domain/run_heart.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

/// **What the four calls take off the phone**, with every field of a run and a
/// plan filled in, against the contract in
/// `supabase/functions/coach/README.md`.
void main() {
  // A Wednesday, in the fourth week of a plan that began on 30 November.
  final now = DateTime(2026, 12, 23, 9);
  final lastWeek = DateTime(2026, 12, 14);

  const paces = <int>[344, 341, 339, 336, 330, 324, 319, 315];
  List<RunSplit> splits() => <RunSplit>[
    for (final (i, seconds) in paces.indexed)
      RunSplit(
        index: i + 1,
        distanceMeters: 1000,
        duration: Duration(seconds: seconds),
        avgHr: 140 + i,
      ),
  ];

  /// 8 km in 44:08, with everything on it a run can hold.
  RunSummary aRun({
    String id = 'secret-id',
    DateTime? at,
    double meters = 8000,
    RunRace? race,
    bool withSplits = true,
  }) => RunSummary(
    id: id,
    startedAt: at ?? DateTime(2026, 12, 23, 7),
    duration: Duration(seconds: (meters * 0.331).round()),
    distanceMeters: meters,
    avgPaceSecondsPerKm: 331,
    elevationGainMeters: 288,
    elevationMaxMeters: 299,
    avgHr: 151,
    maxHr: 178,
    caloriesEst: 433,
    steps: 7654,
    notes: 'Secretnote about my knee, 77 of them',
    race: race,
    heart: const RunHeart(averageBpm: 163, maximumBpm: 184),
    points: <RunPoint>[
      RunPoint(
        latitude: 51.2345,
        longitude: -0.6789,
        accuracyMeters: 5,
        timestamp: now,
      ),
    ],
    splits: withSplits ? splits() : const <RunSplit>[],
  );

  const profile = RunnerProfile(
    currentWeeklyMeters: 34000,
    longestRecentMeters: 14000,
    daysPerWeek: 4,
    availableWeekdays: <int>{2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: Duration(minutes: 22),
    injuryNotes: 'Secretname has a bad achilles',
  );
  PlannedSession session(SessionKind kind, double meters, {int on = 3}) =>
      withDerivedSteps(
        PlannedSession(
          weekday: on,
          kind: kind,
          distanceMeters: meters,
          label: 'Secretplace parkrun',
        ),
        pacesFor(profile)!,
      );

  Future<(StoredPlan, PlanRepository)> aPlan({bool rhythm = false}) async {
    final plans = PlanRepository(
      store: InMemoryPlanStore(),
      now: () => DateTime(2026, 11, 30),
    );
    final plan = await plans.create(
      RunnerProfile(
        goalDistanceMeters: rhythm ? null : 21097.5,
        eventDate: rhythm ? null : DateTime(2027, 2, 21),
        currentWeeklyMeters: 34000,
        longestRecentMeters: 14000,
        daysPerWeek: 4,
        availableWeekdays: const <int>{2, 4, 6, 7},
        timeTrialDistanceMeters: 5000,
        timeTrialDuration: const Duration(minutes: 22),
        injuryNotes: 'Secretname has a bad achilles',
        commitments: rhythm
            ? const <PlanCommitment>[
                PlanCommitment(weekday: 6, label: 'Secretplace parkrun'),
              ]
            : const <PlanCommitment>[],
      ),
    );
    return (plan, plans);
  }

  /// The contract's own bounds, on whatever is about to be sent.
  void allowed(ScreenRequest request) {
    final (Map<String, int> room, String needed) = switch (request.surface) {
      ScreenSurface.runReview => (
        const <String, int>{
          'facts': 1500,
          'splits': 2000,
          'effort': 200,
          'session': 800,
        },
        'facts',
      ),
      ScreenSurface.todayLine => (
        const <String, int>{'session': 800, 'recent': 1500},
        'session',
      ),
      ScreenSurface.planLine => (const <String, int>{'week': 3000}, 'week'),
      ScreenSurface.checkIn => (
        const <String, int>{'week': 3000, 'next_week': 3000},
        'week',
      ),
    };
    expect(request.fields.keys, contains(needed));
    for (final MapEntry(:key, :value) in request.fields.entries) {
      expect(room.keys, contains(key));
      expect(value.trim(), isNotEmpty, reason: key);
      expect(value.length, lessThanOrEqualTo(room[key]!), reason: key);
      // Every figure in it can be read back, or the coach could not use it.
      expect(figuresIn(value), isNotNull, reason: value);

      final said = value.toLowerCase();
      for (final never in <String>[
        'secret', // the id, the note, the race's name, a session's label
        'knee',
        'achilles',
        'parkrun',
        '77',
        '151', '178', '163', '184', // heart rate, typed and measured
        'heart', 'bpm', 'pulse',
        '288', '299', 'climb', 'hill', // elevation
        '433', '7654', // calories and steps
        '51.2', '0.67', // the route
        'so ask',
      ]) {
        expect(said, isNot(contains(never)), reason: value);
      }
      expect(said, isNot(matches(RegExp(r'\bhr\b'))));
    }
  }

  group('a run', () {
    test('its figures, its splits, its effort and its session', () {
      final request = runReviewRequest(
        aRun(),
        splits: splits(),
        effort: 4,
        session: session(SessionKind.easy, 8000),
      );
      allowed(request);
      expect(
        request.fields['facts'],
        'They ran 8 km in 44:08 at 5:31 /km. The app said of it: You finished '
        'faster than you started. First half 5:40 /km, second half 5:22 /km. '
        'That is the way round to do it.',
      );
      expect(
        request.fields['splits'],
        'Its splits, each 1 km and given as pace per kilometre, were 5:44, '
        '5:41, 5:39, 5:36, 5:30, 5:24, 5:19 and 5:15.',
      );
      expect(request.fields['effort'], 'They put the effort at 4 out of 10.');
      expect(
        request.fields['session'],
        allOf(
          startsWith('Easy run, 8 km at '),
          endsWith(
            ' /km. That counts as the distance asked for. $stepsNotKnown',
          ),
        ),
      );
    });

    test('with nothing beside it sends only that', () {
      final request = runReviewRequest(aRun(withSplits: false));
      allowed(request);
      expect(request.fields.keys, <String>['facts']);
      expect(request.fields['facts'], 'They ran 8 km in 44:08 at 5:31 /km.');
    });

    test('a remark that came from heart rate or from climb is left out', () {
      // Four like it, at a higher heart rate, and with far less climb.
      List<RunSummary> before({required int hr, required double climb}) =>
          <RunSummary>[
            for (var i = 1; i <= 5; i++)
              RunSummary(
                id: 'b$i',
                startedAt: now.subtract(Duration(days: i * 3)),
                duration: const Duration(minutes: 44, seconds: 8),
                distanceMeters: 8000,
                avgPaceSecondsPerKm: 331,
                avgHr: hr,
                elevationGainMeters: climb,
              ),
          ];
      for (final (kind, history) in <(RunNoteKind, List<RunSummary>)>[
        (RunNoteKind.effort, before(hr: 172, climb: 288)),
        (RunNoteKind.terrain, before(hr: 151, climb: 20)),
      ]) {
        final run = aRun(withSplits: false);
        expect(RunNote.forRun(run, history: history)!.kind, kind);
        final request = runReviewRequest(run, history: history);
        allowed(request);
        expect(request.fields['facts'], 'They ran 8 km in 44:08 at 5:31 /km.');
      }
    });

    test('a race is one, by its official time and not by its name', () {
      final request = runReviewRequest(
        aRun(
          race: const RunRace(
            distanceMeters: 8000,
            officialTime: Duration(minutes: 43, seconds: 59),
            name: 'Secretplace Dash',
          ),
        ),
        splits: splits(),
        session: session(SessionKind.easy, 8000),
      );
      allowed(request);
      expect(
        request.fields['facts'],
        contains('(a race, official time 43:59)'),
      );
      expect(request.fields.keys, isNot(contains('session')));
    });

    test('splits a correction has left behind are not sent', () {
      final request = runReviewRequest(aRun(meters: 6000), splits: splits());
      expect(request.fields.keys, isNot(contains('splits')));
    });

    test('a marathon’s worth of everything still fits', () {
      final long = <RunSplit>[
        for (var i = 1; i <= 100; i++)
          RunSplit(
            index: i,
            distanceMeters: 1000,
            duration: Duration(seconds: 300 + i),
          ),
      ];
      final run = RunSummary(
        startedAt: now,
        duration: Duration(
          seconds: long.fold(0, (a, s) => a + s.duration.inSeconds),
        ),
        distanceMeters: 100000,
        splits: long,
      );
      allowed(runReviewRequest(run, splits: long, effort: 10));
    });

    test('is the same run whatever unit it is read in, and another once it is '
        'corrected', () {
      expect(reviewedRun(aRun()), reviewedRun(aRun(withSplits: false)));
      expect(reviewedRun(aRun()), isNot(reviewedRun(aRun(meters: 8300))));
      expect(
        reviewedRun(aRun()),
        isNot(reviewedRun(aRun(race: const RunRace(distanceMeters: 8000)))),
      );
      final at = DateTime(2026, 12, 23, 7);
      // The same instant in another time zone, and another start.
      expect(reviewedRun(aRun(at: at.toUtc())), reviewedRun(aRun(at: at)));
      expect(
        reviewedRun(aRun(at: at.add(const Duration(hours: 1)))),
        isNot(reviewedRun(aRun(at: at))),
      );
      // Figures only: no word in it can be changed by a later version.
      expect(reviewedRun(aRun()), matches(RegExp(r'^[\d. -]+$')));
    });
  });

  group('today', () {
    test('its session and the few days before it', () {
      final request = todayLineRequest(
        session: session(SessionKind.threshold, 10000),
        strength: false,
        runs: <RunSummary>[
          aRun(id: 'mon', at: DateTime(2026, 12, 21, 7)),
          aRun(id: 'long ago', at: DateTime(2026, 12, 1, 7)),
        ],
        today: now,
        efforts: const <String, int>{'mon': 4},
      );
      allowed(request);
      expect(request.fields['session'], startsWith('Threshold run, 10 km. '));
      expect(
        request.fields['recent'],
        'On Monday they ran 8 km in 44:08 at 5:31 /km, and put the effort at 4 '
        'out of 10. They did not run yesterday, on Sunday or on Saturday.',
      );
    });

    test('a day with nothing set says so', () {
      final request = todayLineRequest(
        session: null,
        strength: false,
        runs: const <RunSummary>[],
        today: now,
      );
      allowed(request);
      expect(request.fields, const <String, String>{
        'session': 'Nothing is set for today.',
      });
    });

    test('and a day with only strength says that', () {
      final request = todayLineRequest(
        session: null,
        strength: true,
        runs: const <RunSummary>[],
        today: now,
      );
      expect(
        request.fields['session'],
        'Strength is set for today, and no run.',
      );
    });
  });

  group('the plan’s week', () {
    test('where it is and how it stands', () async {
      final (plan, plans) = await aPlan();
      final week = await plans.weekFor(plan, plan.weekOn(now));
      final request = planLineRequest(
        plan: plan,
        week: week,
        runs: <RunSummary>[aRun(at: DateTime(2026, 12, 22, 7))],
        today: now,
      )!;
      allowed(request);
      expect(
        request.fields['week'],
        matches(
          RegExp(
            r'^They are in week 4 of 12 of a 21 km block\. This is a \w+ '
            r'week of about \d+ km\. They have run 8 km this week, and '
            r'[\d.]+ km is still set\.$',
          ),
        ),
      );
    });

    test('a habit names no race and none of its regular runs', () async {
      final (plan, plans) = await aPlan(rhythm: true);
      final week = await plans.weekFor(plan, plan.weekOn(now));
      final request = planLineRequest(
        plan: plan,
        week: week,
        runs: const <RunSummary>[],
        today: now,
      )!;
      allowed(request);
      expect(request.fields['week'], contains('the same shape every week'));
    });

    test('nothing before the plan has started', () async {
      final (plan, plans) = await aPlan();
      final week = await plans.weekFor(plan, plan.weekOn(now));
      expect(
        planLineRequest(
          plan: plan,
          week: week,
          runs: const <RunSummary>[],
          today: DateTime(2026, 11, 28),
        ),
        isNull,
      );
    });
  });

  group('the check-in', () {
    test('the week that ended and the one it leads to', () async {
      final (plan, plans) = await aPlan();
      final request = checkInRequest(
        plan: plan,
        monday: lastWeek,
        week: await plans.weekFor(plan, plan.weekOn(lastWeek)),
        next: await plans.weekFor(plan, plan.weekOn(now)),
        runs: <RunSummary>[
          aRun(id: 'tue', at: DateTime(2026, 12, 15, 7)),
          aRun(at: DateTime(2026, 12, 22, 7)),
        ],
        efforts: const <String, int>{'tue': 9},
        today: now,
      );
      allowed(request);
      final week = request.fields['week']!;
      expect(week, startsWith('Week 3 of 12, a '));
      expect(week, contains('They ran 8 km that week, and '));
      expect(week, contains('On Tuesday they put the effort at 9 out of 10.'));
      expect(week, contains('No run is logged for it.'));
      expect(week, endsWith(stepsNotKnown));
      expect(
        request.fields['next_week'],
        matches(RegExp(r'^Week 4 of 12, a \w+ week\. [\d.]+ km is set in all')),
      );
      expect(request.hasNextWeek, isTrue);
    });

    test('with the plan over there is no next week', () async {
      final (plan, plans) = await aPlan();
      final last = addDays(plan.startDate, 7 * 11);
      final request = checkInRequest(
        plan: plan,
        monday: last,
        week: await plans.weekFor(plan, plan.weekOn(last)),
        next: null,
        runs: const <RunSummary>[],
        today: addDays(last, 7),
      );
      allowed(request);
      expect(request.hasNextWeek, isFalse);
    });
  });

  test('in miles, every figure is in miles', () async {
    final (plan, plans) = await aPlan();
    final week = await plans.weekFor(plan, plan.weekOn(now));
    const unit = UnitSystem.imperial;
    for (final request in <ScreenRequest>[
      runReviewRequest(
        aRun(),
        splits: splits(),
        session: session(SessionKind.threshold, 10000),
        unit: unit,
      ),
      todayLineRequest(
        session: session(SessionKind.threshold, 10000),
        strength: true,
        runs: <RunSummary>[aRun(at: DateTime(2026, 12, 21, 7))],
        today: now,
        unit: unit,
      ),
      planLineRequest(
        plan: plan,
        week: week,
        runs: <RunSummary>[aRun(at: DateTime(2026, 12, 21, 7))],
        today: now,
        unit: unit,
      )!,
    ]) {
      allowed(request);
      expect(request.fields.values.join(' '), isNot(contains(' km')));
    }
  });
}
