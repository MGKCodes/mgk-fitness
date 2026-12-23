/// The Today tab, one plate to a state.
///
/// **On a fixed day.** The shell reads the phone's clock, so a plate of the
/// shell changes with the weekday it is drawn on. These hand [HomeTab] what the
/// shell would, for Thursday 14 January 2027, and put the shell's own tabs over
/// it. `shell.dart` still draws the same tab the long way round.
///
///     flutter test test/plates/today.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_history.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/week_progress.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_labels.dart';
import 'package:mgk_run/src/features/home/presentation/home_last_run.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/home_tab.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_units/mgk_units.dart';

import 'longest_words.dart';
import 'plate.dart';

final DateTime _now = DateTime(2027, 1, 14, 7, 30);
final DateTime _monday = DateTime(2027, 1, 11);

final TrainingPaces _paces = pacesFor(
  const RunnerProfile(
    currentWeeklyMeters: 35000,
    longestRecentMeters: 14000,
    daysPerWeek: 4,
    availableWeekdays: <int>{2, 4, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: Duration(minutes: 23),
  ),
)!;

const SkeletonWeek _slot = SkeletonWeek(
  index: 6,
  phase: Phase.build,
  volumeMeters: 35000,
  longRunMeters: 16000,
);

PlannedSession _session(SessionKind kind, double km, {int on = 4}) =>
    withDerivedSteps(
      PlannedSession(weekday: on, kind: kind, distanceMeters: km * 1000),
      _paces,
    );

/// Tuesday easy, Thursday [today], Saturday easy, Sunday long.
TrainingWeek _week(PlannedSession? today, {bool monday = false}) =>
    TrainingWeek(
      skeletonIndex: 6,
      sessions: <PlannedSession>[
        if (monday) _session(SessionKind.threshold, 6, on: 1),
        _session(SessionKind.easy, 6, on: 2),
        ?today,
        _session(SessionKind.easy, 5, on: 6),
        _session(SessionKind.long, 16, on: 7),
      ],
    );

TodayView _view(
  PlannedSession? session, {
  PlannedSession? support,
  RaceOutlook? race,
  DateTime? startsOn,
  PlannedSession? first,
}) => TodayView(
  slot: _slot,
  session: session,
  support: support,
  race: race,
  startsOn: startsOn,
  firstSession: first,
  status: SessionStatus.planned,
  heading: 'Today',
);

final RunSummary _tuesday = RunSummary(
  id: 'tue',
  startedAt: DateTime(2027, 1, 12, 7, 10),
  duration: const Duration(minutes: 36, seconds: 18),
  distanceMeters: 6100,
  avgPaceSecondsPerKm: 357,
);

final RunSummary _thisMorning = RunSummary(
  id: 'thu',
  startedAt: DateTime(2027, 1, 14, 6, 20),
  duration: const Duration(minutes: 42, seconds: 5),
  distanceMeters: 8020,
  avgPaceSecondsPerKm: 315,
);

final RunSummary _race = RunSummary(
  id: 'race',
  startedAt: DateTime(2027, 1, 13, 9),
  duration: const Duration(hours: 1, minutes: 48, seconds: 40),
  distanceMeters: 21280,
  avgPaceSecondsPerKm: 306,
);

/// The seven weeks before this one, in kilometres, for the chart.
const List<double> _before = <double>[24, 27, 30, 24, 32, 35, 38];

/// What the shell hands the tab, worked out from [runs] and [week] with the
/// same functions the shell uses.
Widget _today({
  TodayView? view,
  TrainingWeek? week,
  List<RunSummary>? runs,
  bool asksCoach = true,
  bool missed = false,
  CoachAccess access = CoachAccess.subscribed,
  PlannedAgainst? against,
  int? daysToRace,
  bool raceCanClose = false,
  UnitSystem unit = UnitSystem.metric,
  String? coachLine,
}) {
  final log = runs ?? <RunSummary>[_tuesday];
  final standing = weekStanding(
    week: week,
    weekStart: _monday,
    now: _now,
    runs: log,
  );
  return Stack(
    children: <Widget>[
      HomeTab(
        now: _now,
        unit: unit,
        onRecord: () {},
        onOpenPlan: () {},
        today: view,
        thisWeek: week,
        outcomes: week == null
            ? const <int, DayOutcome>{}
            : weekOutcomes(
                week: week,
                weekStart: _monday,
                now: _now,
                runs: log,
              ),
        missed: missed
            ? missedPromptFor(
                week: week!,
                weekStart: _monday,
                now: _now,
                runs: log,
                unit: unit,
              )
            : null,
        standing: standing,
        consistency: consistencyGrid(runs: log, now: _now),
        ranMeters: <int, double>{
          for (final run in log)
            if (!run.startedAt.isBefore(_monday))
              run.startedAt.weekday: run.distanceMeters,
        },
        volumes: log.isEmpty
            ? const <WeekVolume>[]
            : <WeekVolume>[
                for (final (int i, double km) in _before.indexed)
                  WeekVolume(
                    weekStart: addDays(_monday, 7 * (i - 7)),
                    meters: km * 1000,
                    isCurrent: false,
                  ),
                WeekVolume(
                  weekStart: _monday,
                  meters: standing.ranMeters,
                  isCurrent: true,
                ),
              ],
        daysToRace: daysToRace,
        lastRun: log.firstOrNull,
        lastRunAgainst: against,
        hasRuns: log.isNotEmpty,
        access: access,
        onOpenRun: (_) {},
        onUpgrade: () {},
        onAskCoach: asksCoach ? (_) {} : null,
        onPutToCoach: asksCoach ? (_) {} : null,
        coachLine: coachLine,
        onAddTreadmillRun: () {},
        onCloseRace: raceCanClose ? () {} : null,
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: ShellTabs(
          selectedIndex: HomeTabs.today,
          onSelected: (_) {},
          hasCoach: true,
          coachUnread: false,
        ),
      ),
    ],
  );
}

/// The app's own words for a race [days] away, so a change to them shows here.
RaceOutlook _raceIn(int days) =>
    raceOutlookFor(_planRacing(addDays(DateTime(2027, 1, 14), days)), _now)!;

StoredPlan _planRacing(DateTime date) => StoredPlan(
  id: 'plate',
  profile: RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: date,
    currentWeeklyMeters: 35000,
    longestRecentMeters: 14000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
  ),
  skeleton: const PlanSkeleton(weeks: <SkeletonWeek>[_slot]),
  startDate: _monday,
);

void main() {
  final threshold = _session(SessionKind.threshold, 8);

  Widget main({UnitSystem unit = UnitSystem.metric}) => _today(
    view: _view(threshold),
    week: _week(threshold),
    daysToRace: 45,
    unit: unit,
  );

  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget page, {
    Size size = kPhone,
    double textScale = 1,
    Future<void> Function(WidgetTester tester)? then,
  }) => plate(
    tester,
    name,
    textScale == 1
        ? page
        : Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: page,
            ),
          ),
    size: size,
    drive: (tester) async {
      await tester.pumpAndSettle();
      if (then != null) {
        await then(tester);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> Function(WidgetTester) scroll(double by) =>
      (tester) => tester.drag(find.byType(ListView), Offset(0, -by));

  testWidgets('reps', (t) => draw(t, 'today-session', main()));
  testWidgets(
    'reps, the narrowest phone',
    (t) => draw(t, 'today-session-small', main(), size: kSmallPhone),
  );
  testWidgets(
    'reps, the widest phone',
    (t) => draw(t, 'today-session-max', main(), size: kMaxPhone),
  );
  testWidgets(
    'reps, large text',
    (t) => draw(t, 'today-session-large-text', main(), textScale: 1.6),
  );
  testWidgets(
    'reps, the narrowest phone with large text',
    (t) => draw(
      t,
      'today-session-small-large-text',
      main(),
      size: kSmallPhone,
      textScale: 1.6,
    ),
  );
  testWidgets(
    'reps, in miles',
    (t) => draw(t, 'today-session-miles', main(unit: UnitSystem.imperial)),
  );
  testWidgets(
    'reps, the effort opened',
    (t) => draw(
      t,
      'today-session-effort-open',
      main(),
      then: (t) => t.tap(find.byIcon(Icons.expand_more)),
    ),
  );
  testWidgets(
    'reps, scrolled to the end',
    (t) => draw(t, 'today-session-scrolled', main(), then: scroll(2000)),
  );
  testWidgets(
    'the end of the page, the narrowest phone with large text',
    (t) => draw(
      t,
      'today-scrolled-small-large-text',
      main(),
      size: kSmallPhone,
      textScale: 1.6,
      then: scroll(1000),
    ),
  );

  // What the coach wrote for the day. `today-session` and `today-rest` are the
  // same days with the app's own words, and with none.
  const line =
      'Tuesday was easy and you kept it that way, so there is room for this.';
  for (final (String name, String says, Size size, double text)
      in <(String, String, Size, double)>[
        ('', line, kPhone, 1),
        ('-small', line, kSmallPhone, 1),
        ('-longest', longestLine, kPhone, 1),
        ('-longest-small', longestLine, kSmallPhone, 1),
        ('-longest-small-large-text', longestLine, kSmallPhone, 1.6),
        ('-longest-max', longestLine, kMaxPhone, 1),
      ]) {
    testWidgets(
      'the coach’s line$name',
      (t) => draw(
        t,
        'today-coach-line$name',
        _today(
          view: _view(threshold),
          week: _week(threshold),
          daysToRace: 45,
          coachLine: says,
        ),
        size: size,
        textScale: text,
        // The longest is under the fold on a small phone.
        then: name.startsWith('-longest-small')
            ? (t) => t.ensureVisible(find.text(longestLine))
            : null,
      ),
    );
  }
  testWidgets(
    'the coach’s line on a rest day',
    (t) => draw(
      t,
      'today-coach-line-rest',
      _today(
        view: _view(null),
        week: _week(null),
        daysToRace: 45,
        coachLine:
            'Nothing today, and that is on purpose. Tuesday is still settling.',
      ),
    ),
  );

  for (final (String name, PlannedSession session)
      in <(String, PlannedSession)>[
        ('easy', _session(SessionKind.easy, 6)),
        ('long', _session(SessionKind.long, 16)),
        ('steady', _session(SessionKind.marathonPace, 12)),
        ('intervals', _session(SessionKind.interval, 7)),
        ('time-trial', _session(SessionKind.timeTrial, 5)),
      ]) {
    testWidgets(
      name,
      (t) => draw(
        t,
        'today-session-$name',
        _today(view: _view(session), week: _week(session), daysToRace: 45),
      ),
    );
  }

  for (final (String name, PlannedSession session)
      in <(String, PlannedSession)>[
        ('easy', _session(SessionKind.easy, 6)),
        ('time-trial', _session(SessionKind.timeTrial, 5)),
      ]) {
    testWidgets(
      '$name, in miles',
      (t) => draw(
        t,
        'today-session-$name-miles',
        _today(
          view: _view(session),
          week: _week(session),
          daysToRace: 45,
          unit: UnitSystem.imperial,
        ),
      ),
    );
  }

  testWidgets(
    'no coach in the build',
    (t) => draw(
      t,
      'today-session-no-coach',
      _today(view: _view(threshold), week: _week(threshold), asksCoach: false),
    ),
  );
  testWidgets(
    'today is already run',
    (t) => draw(
      t,
      'today-session-run',
      _today(
        view: _view(threshold),
        week: _week(threshold),
        runs: <RunSummary>[_thisMorning, _tuesday],
        daysToRace: 45,
      ),
    ),
  );
  testWidgets(
    'a missed session',
    (t) => draw(
      t,
      'today-missed',
      _today(
        view: _view(threshold),
        week: _week(threshold, monday: true),
        missed: true,
        daysToRace: 45,
      ),
    ),
  );
  testWidgets(
    'a missed session, the narrowest phone',
    (t) => draw(
      t,
      'today-missed-small',
      _today(
        view: _view(threshold),
        week: _week(threshold, monday: true),
        missed: true,
        daysToRace: 45,
      ),
      size: kSmallPhone,
    ),
  );
  testWidgets(
    'a rest day',
    (t) => draw(
      t,
      'today-rest',
      _today(view: _view(null), week: _week(null), daysToRace: 45),
    ),
  );
  testWidgets('a strength day', (t) {
    const gym = PlannedSession(
      weekday: 4,
      kind: SessionKind.strength,
      distanceMeters: 0,
    );
    return draw(
      t,
      'today-strength',
      _today(
        view: _view(null, support: gym),
        week: _week(gym),
        daysToRace: 45,
      ),
    );
  });
  testWidgets(
    'the plan has not started',
    (t) => draw(
      t,
      'today-plan-not-started',
      _today(
        view: _view(
          null,
          startsOn: DateTime(2027, 1, 18),
          first: _session(SessionKind.easy, 5, on: 2),
        ),
        daysToRace: 87,
      ),
    ),
  );
  testWidgets(
    'no plan',
    (t) => draw(t, 'today-no-plan', _today(access: CoachAccess.free)),
  );
  testWidgets(
    'no plan, and run today',
    (t) => draw(
      t,
      'today-no-plan-run',
      _today(
        runs: <RunSummary>[_thisMorning, _tuesday],
        access: CoachAccess.free,
      ),
    ),
  );
  testWidgets(
    'the first launch',
    (t) => draw(
      t,
      'today-first-launch',
      _today(runs: const <RunSummary>[], access: CoachAccess.free),
    ),
  );
  testWidgets(
    'the first launch, scrolled',
    (t) => draw(
      t,
      'today-first-launch-scrolled',
      _today(runs: const <RunSummary>[], access: CoachAccess.free),
      then: scroll(2000),
    ),
  );

  final taper = _session(SessionKind.easy, 5);
  // Race week as `buildRaceWeek` makes it: easy, the day before off, and no
  // session on the day.
  final raceWeek = TrainingWeek(
    skeletonIndex: 6,
    sessions: <PlannedSession>[_session(SessionKind.easy, 6, on: 2), taper],
  );
  final raceToday = TrainingWeek(
    skeletonIndex: 6,
    sessions: <PlannedSession>[_session(SessionKind.easy, 6, on: 2)],
  );
  testWidgets(
    'race week, the race on Sunday',
    (t) => draw(
      t,
      'today-race-week',
      _today(
        view: _view(taper, race: _raceIn(3)),
        week: raceWeek,
        daysToRace: 3,
      ),
    ),
  );
  testWidgets(
    'the run-up to a race',
    (t) => draw(
      t,
      'today-race-run-up',
      _today(
        // Next week's race, so this week still has its long run.
        view: _view(taper, race: _raceIn(8)),
        week: _week(taper),
        daysToRace: 8,
      ),
    ),
  );
  testWidgets(
    'race day',
    (t) => draw(
      t,
      'today-race-day',
      _today(
        view: _view(null, race: _raceIn(0)),
        week: raceToday,
        daysToRace: 0,
        raceCanClose: true,
      ),
    ),
  );
  testWidgets(
    'race day, with a run already recorded',
    (t) => draw(
      t,
      'today-race-day-run',
      _today(
        view: _view(null, race: _raceIn(0)),
        week: raceToday,
        runs: <RunSummary>[_thisMorning, _tuesday],
        daysToRace: 0,
        raceCanClose: true,
      ),
    ),
  );
  testWidgets(
    'the morning after a race',
    (t) => draw(
      t,
      'today-race-after',
      _today(
        view: _view(null, race: _raceIn(-1)),
        week: TrainingWeek(
          skeletonIndex: 6,
          sessions: <PlannedSession>[_session(SessionKind.easy, 6, on: 1)],
        ),
        runs: <RunSummary>[_race, _tuesday],
        daysToRace: -1,
        raceCanClose: true,
      ),
    ),
  );

  final against = PlannedAgainst(
    session: _session(SessionKind.easy, 6, on: 2),
    targetPace: paceFor(SessionKind.easy, _paces),
  );
  testWidgets(
    'the last run against the plan',
    (t) => draw(
      t,
      'today-last-run-subscribed',
      _today(
        view: _view(threshold),
        week: _week(threshold),
        against: against,
        daysToRace: 45,
      ),
      then: scroll(560),
    ),
  );
  testWidgets(
    'the last run with no subscription',
    (t) => draw(
      t,
      'today-last-run-free',
      _today(
        view: _view(threshold),
        week: _week(threshold),
        against: against,
        access: CoachAccess.free,
        daysToRace: 45,
      ),
      then: scroll(560),
    ),
  );
}
