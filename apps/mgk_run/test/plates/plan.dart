/// The Plan tab and the screens it opens, one plate to a state.
///
/// **On a fixed day**, as `today.dart` is: Thursday 14 January 2027, week 6 of
/// a 12-week block for a half marathon on Sunday 28 February. `shell.dart`
/// still draws the tab the long way round, on whatever day it is run.
///
///     flutter test test/plates/plan.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/data/adaptation_service.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/readiness.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/adjust_reasons_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_arc_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_block_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_calendar_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_brief_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_adjust_sheet.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_detail_screen.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import 'longest_words.dart';
import 'plate.dart';

final DateTime _now = DateTime(2027, 1, 14, 7, 30);
final DateTime _start = DateTime(2026, 12, 7);

RunnerProfile _profile({
  double? goal = 21097.5,
  DateTime? race,
  bool dated = true,
  bool trial = true,
  double weekly = 30000,
  List<PlanCommitment> commitments = const <PlanCommitment>[],
}) => RunnerProfile(
  goalDistanceMeters: goal,
  eventDate: dated ? race ?? DateTime(2027, 2, 28) : null,
  currentWeeklyMeters: weekly,
  longestRecentMeters: 12000,
  daysPerWeek: 4,
  availableWeekdays: const <int>{2, 4, 6, 7},
  commitments: commitments,
  timeTrialDistanceMeters: trial ? 5000 : null,
  timeTrialDuration: trial ? const Duration(minutes: 23) : null,
);

final TrainingPaces _paces = pacesFor(_profile())!;

StoredPlan _planOf(
  RunnerProfile profile, {
  DateTime? start,
  int? weeks,
  PlanSkeleton? skeleton,
}) => StoredPlan(
  id: 'plate',
  profile: profile,
  skeleton:
      skeleton ?? buildSkeleton(profile, now: start ?? _start, weeks: weeks),
  startDate: start ?? _start,
);

final StoredPlan _half = _planOf(_profile(), weeks: 12);

/// A marathon [weeks] weeks off, planned from the first day (ADR-0053).
StoredPlan _far(int weeks) => _planOf(
  _profile(goal: 42195, race: addDays(_start, weeks * 7 - 1), weekly: 25000),
);

/// Built on a Monday before 2.0.0: twelve weeks for a race in the thirteenth.
final StoredPlan _before2 = _planOf(
  _profile(race: DateTime(2027, 3, 7)),
  weeks: 12,
);

final StoredPlan _horizon = _planOf(_profile(dated: false));

final StoredPlan _rhythm = _planOf(
  _profile(
    goal: null,
    dated: false,
    commitments: const <PlanCommitment>[
      PlanCommitment(weekday: DateTime.saturday, label: 'parkrun'),
    ],
  ),
);

PlannedSession _session(SessionKind kind, double km, {int on = 4}) =>
    withDerivedSteps(
      PlannedSession(weekday: on, kind: kind, distanceMeters: km * 1000),
      _paces,
    );

/// Tuesday easy, Thursday [today], Saturday easy, Sunday long.
TrainingWeek _week({
  PlannedSession? today,
  bool rest = false,
  bool strength = false,
}) => TrainingWeek(
  skeletonIndex: 6,
  sessions: <PlannedSession>[
    if (strength)
      const PlannedSession(
        weekday: 1,
        kind: SessionKind.strength,
        distanceMeters: 0,
      ),
    _session(SessionKind.easy, 6, on: 2),
    if (!rest) today ?? _session(SessionKind.threshold, 8),
    _session(SessionKind.easy, 5, on: 6),
    _session(SessionKind.long, 16, on: 7),
  ],
);

TrainingWeek _drawn(StoredPlan plan, int index) => weekWithDerivedSteps(
  draftWeekFor(plan, plan.skeleton.weeks[index - 1]),
  _paces,
);

RunSummary _run(DateTime at, double meters) => RunSummary(
  id: '$at',
  startedAt: at,
  duration: Duration(seconds: (meters / 1000 * 355).round()),
  distanceMeters: meters,
  avgPaceSecondsPerKm: 355,
);

final RunSummary _tuesday = _run(DateTime(2027, 1, 12, 7, 10), 6100);

Widget _plan(
  StoredPlan? plan, {
  TrainingWeek? week,
  bool loading = false,
  DateTime? now,
  List<RunSummary>? runs,
  SessionStatus? Function(int weekday)? statusFor,
  bool coach = true,
  bool adjust = true,
  bool build = true,
  UnitSystem unit = UnitSystem.metric,
  String? coachLine,
}) {
  final DateTime at = now ?? _now;
  final int index = plan == null
      ? 0
      : plan.weekIndexOn(plan.hasStartedBy(at) ? at : plan.startDate);
  return Stack(
    children: <Widget>[
      PlanScreen(
        plan: plan,
        weeks: plan == null || loading
            ? const <int, TrainingWeek>{}
            : <int, TrainingWeek>{index: week ?? _drawn(plan, index)},
        now: at,
        runs: runs ?? <RunSummary>[_tuesday],
        statusFor: statusFor,
        paces: _paces,
        onBuildPlan: build ? () {} : null,
        onReplacePlan: coach ? () {} : null,
        onOpenBlock: () {},
        onOpenCalendar: () {},
        onAskAboutSession: coach ? (_) {} : null,
        onPutToCoach: coach ? (_) {} : null,
        coachLine: coachLine,
        onAdjustWeek: coach && adjust ? () {} : null,
        unit: unit,
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: ShellTabs(
          selectedIndex: HomeTabs.plan,
          onSelected: (_) {},
          hasCoach: coach,
          coachUnread: false,
        ),
      ),
    ],
  );
}

/// [page] with a page under it, which is what gives it its way back.
Widget _pushed(Widget page) => Navigator(
  onGenerateInitialRoutes: (_, _) => <Route<void>>[
    for (final Widget at in <Widget>[const SizedBox.shrink(), page])
      PageRouteBuilder<void>(pageBuilder: (_, _, _) => at),
  ],
);

Widget _calendar(
  StoredPlan plan, {
  DateTime? now,
  UnitSystem unit = UnitSystem.metric,
  SessionStatus? Function(int weekday)? statusFor,
  Map<int, TrainingWeek> weeks = const <int, TrainingWeek>{},
}) => _pushed(
  PlanCalendarScreen(
    plan: plan,
    weeks: weeks,
    now: now ?? _now,
    unit: unit,
    statusFor: statusFor,
    onOpenWeek: (_, _) {},
  ),
);

Widget _block(
  StoredPlan plan, {
  DateTime? now,
  UnitSystem unit = UnitSystem.metric,
  bool ready = false,
  Map<int, TrainingWeek> weeks = const <int, TrainingWeek>{},
}) => _pushed(
  PlanBlockScreen(
    plan: plan,
    weeks: weeks,
    now: now ?? _now,
    unit: unit,
    readiness: ready
        ? assessReadiness(plan.profile, <RunSummary>[
            _tuesday,
            _run(DateTime(2027, 1, 10, 9), 21300),
          ], now: _now)
        : null,
  ),
);

Widget _brief(
  PlannedSession? session, {
  int day = 14,
  bool coach = true,
  bool trial = true,
  UnitSystem unit = UnitSystem.metric,
}) => _over(
  (context) => SessionBriefSheet.show(
    context,
    session: session,
    date: DateTime(2027, 1, day),
    paces: trial ? _paces : null,
    unit: unit,
    onAskCoach: coach ? (_) {} : null,
  ),
);

/// The Plan tab with a sheet opened over it by a press nobody sees.
Widget _over(void Function(BuildContext context) open) => Stack(
  children: <Widget>[
    _plan(_half, week: _week()),
    Builder(
      builder: (context) => Align(
        alignment: Alignment.topLeft,
        child: GestureDetector(
          key: const ValueKey<String>('open'),
          behavior: HitTestBehavior.opaque,
          onTap: () => open(context),
          child: const SizedBox.square(dimension: 20),
        ),
      ),
    ),
  ],
);

Future<void> _open(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 700));
  await tester.tap(find.byKey(const ValueKey<String>('open')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

/// Answers with [revised], or cannot.
class _Client implements PlanClient {
  _Client(this.revised);
  final TrainingWeek? revised;

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async => revised;

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async => null;

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async => null;
}

void main() {
  Future<void> draw(
    WidgetTester tester,
    String name,
    Widget page, {
    Size size = kPhone,
    double textScale = 1,
    double scroll = 0,
    Future<void> Function(WidgetTester tester)? then,
  }) async {
    // On the phone, not round the page: a sheet is not inside the page.
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await plate(
      tester,
      'plan-tab-$name',
      page,
      size: size,
      drive: (tester) async {
        if (then != null) {
          await then(tester);
        } else {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1400));
        }
        if (scroll != 0) {
          // By the controller, not a drag: a fling ends somewhere else each time.
          final position = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .first
              .position;
          position.jumpTo(
            scroll.clamp(position.minScrollExtent, position.maxScrollExtent),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1400));
          // What was first built down here has still to come in.
          await tester.pump(const Duration(milliseconds: 1400));
        }
      },
    );
  }

  void state(
    String name,
    Widget Function() page, {
    Size size = kPhone,
    double textScale = 1,
    double scroll = 0,
    Future<void> Function(WidgetTester tester)? then,
  }) => testWidgets(
    name,
    (tester) => draw(
      tester,
      name,
      page(),
      size: size,
      textScale: textScale,
      scroll: scroll,
      then: then,
    ),
  );

  group('the tab', () {
    state('week', () => _plan(_half, week: _week()));
    // What the coach wrote about it. `week` is the app's own line.
    for (final (String name, String says, Size size, double text)
        in <(String, String, Size, double)>[
          (
            'coach-line',
            'This is a week to repeat, not to beat. Sunday is what it is for.',
            kPhone,
            1,
          ),
          ('coach-line-longest', longestLine, kPhone, 1),
          ('coach-line-longest-320', longestLine, kSmallPhone, 1),
          ('coach-line-longest-320-large-text', longestLine, kSmallPhone, 1.6),
          ('coach-line-longest-430', longestLine, kMaxPhone, 1),
        ]) {
      state(
        name,
        () => _plan(_half, week: _week(), coachLine: says),
        size: size,
        textScale: text,
        // The longest is under the fold.
        scroll: says == longestLine ? 5000 : 0,
      );
    }
    state('week-foot', () => _plan(_half, week: _week()), scroll: 900);
    state(
      'week-miles',
      () => _plan(_half, week: _week(), unit: UnitSystem.imperial),
    );
    state('week-320', () => _plan(_half, week: _week()), size: kSmallPhone);
    state(
      'week-320-foot',
      () => _plan(_half, week: _week()),
      size: kSmallPhone,
      scroll: 900,
    );
    state('week-430', () => _plan(_half, week: _week()), size: kMaxPhone);
    state('week-large-text', () => _plan(_half, week: _week()), textScale: 1.6);
    state(
      'week-large-text-320',
      () => _plan(_half, week: _week()),
      size: kSmallPhone,
      textScale: 1.6,
      scroll: 330,
    );
    state(
      'week-large-text-foot',
      () => _plan(_half, week: _week()),
      textScale: 1.6,
      scroll: 2000,
    );
    // Monday's run was on a rest day, and Tuesday was missed.
    state(
      'missed-and-extra',
      () => _plan(
        _half,
        week: _week(),
        runs: <RunSummary>[_run(DateTime(2027, 1, 11, 18), 4300)],
      ),
    );
    state(
      'marked',
      () => _plan(
        _half,
        week: _week(strength: true),
        runs: const <RunSummary>[],
        statusFor: (day) => switch (day) {
          1 => SessionStatus.completed,
          2 => SessionStatus.skipped,
          _ => null,
        },
      ),
    );
    state(
      'today-run',
      () => _plan(
        _half,
        week: _week(),
        runs: <RunSummary>[_run(DateTime(2027, 1, 14, 6, 20), 8020), _tuesday],
      ),
    );
    state('today-rest', () => _plan(_half, week: _week(rest: true)));
    state(
      'today-strength',
      () => _plan(
        _half,
        week: _week(
          today: const PlannedSession(
            weekday: 4,
            kind: SessionKind.strength,
            distanceMeters: 0,
          ),
        ),
      ),
    );
    state(
      'today-time-trial',
      () =>
          _plan(_half, week: _week(today: _session(SessionKind.timeTrial, 8))),
    );
    state(
      'long-run-done',
      () => _plan(
        _half,
        now: DateTime(2027, 1, 17, 18),
        week: _week(),
        runs: <RunSummary>[_run(DateTime(2027, 1, 17, 9), 15940), _tuesday],
      ),
    );
    state(
      'hard-run-done',
      () => _plan(
        _half,
        week: _week(),
        runs: <RunSummary>[
          _run(DateTime(2027, 1, 14, 6), 8020),
          _run(DateTime(2027, 1, 3, 9), 21000),
        ],
      ),
    );
    state('deload', () => _plan(_half, now: DateTime(2027, 1, 7, 8)));
    state('taper', () => _plan(_half, now: DateTime(2027, 2, 18, 8)));
    state('race-week', () => _plan(_half, now: DateTime(2027, 2, 24, 8)));
    state(
      'race-day',
      () => _plan(_half, now: DateTime(2027, 2, 28, 7), adjust: false),
    );
    state(
      'after-the-race',
      () => _plan(
        _half,
        now: DateTime(2027, 3, 2, 8),
        adjust: false,
        runs: <RunSummary>[_run(DateTime(2027, 2, 28, 9), 21280)],
      ),
    );
    state(
      'not-started',
      () => _plan(
        _half,
        now: DateTime(2026, 12, 3, 8),
        runs: const <RunSummary>[],
      ),
    );
    state('loading-week', () => _plan(_half, loading: true));
    state('no-coach', () => _plan(_half, week: _week(), coach: false));
    state('no-adjust', () => _plan(_half, week: _week(), adjust: false));
    for (final (String at, Size size) in <(String, Size)>[
      ('-320', kSmallPhone),
      ('-430', kMaxPhone),
    ]) {
      state(
        'race-week$at',
        () => _plan(_half, now: DateTime(2027, 2, 24, 8)),
        size: size,
      );
    }
    state(
      'race-week-large-text',
      () => _plan(_half, now: DateTime(2027, 2, 24, 8)),
      textScale: 1.6,
      scroll: 400,
    );
    state(
      'loading',
      () => const PlanLoading(),
      // Where the ring is most of the way round.
      then: (tester) async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 650));
      },
    );
    state('unreadable', () => PlanUnreadable(onRetry: () {}));
    state(
      'unreadable-320',
      () => PlanUnreadable(onRetry: () {}),
      size: kSmallPhone,
      textScale: 1.6,
    );
    state('none', () => _plan(null));
    state('none-no-coach', () => _plan(null, build: false, coach: false));
    state('none-320', () => _plan(null), size: kSmallPhone);
    state('horizon', () => _plan(_horizon));
    state('rhythm', () => _plan(_rhythm));
    state('60-weeks', () => _plan(_far(60)));
    state('105-weeks', () => _plan(_far(105)));
    state('105-weeks-320', () => _plan(_far(105)), size: kSmallPhone);
    state(
      '105-weeks-late',
      () => _plan(_far(105), now: DateTime(2028, 11, 2, 8)),
    );
    state(
      'old-plan-last-week',
      () => _plan(_before2, now: DateTime(2027, 2, 25, 8)),
    );
    state(
      'old-plan-race-week',
      () => _plan(_before2, now: DateTime(2027, 3, 4, 8), adjust: false),
    );
    state(
      'old-plan-race-week-foot',
      () => _plan(_before2, now: DateTime(2027, 3, 4, 8), adjust: false),
      scroll: 900,
    );
  });

  group('the calendar', () {
    final marks = <int, TrainingWeek>{6: _week(strength: true)};
    SessionStatus? status(int day) => switch (day) {
      1 => SessionStatus.completed,
      2 => SessionStatus.skipped,
      _ => null,
    };

    state('calendar', () => _calendar(_half, weeks: marks, statusFor: status));
    state('calendar-earlier', () => _calendar(_half), scroll: -420);
    state('calendar-end', () => _calendar(_half), scroll: 3000);
    state(
      'calendar-race-week',
      () => _calendar(_half, now: DateTime(2027, 2, 24, 8)),
    );
    state('calendar-miles', () => _calendar(_half, unit: UnitSystem.imperial));
    state(
      'calendar-320',
      () => _calendar(_half, weeks: marks, statusFor: status),
      size: kSmallPhone,
    );
    state(
      'calendar-320-miles',
      () => _calendar(_half, unit: UnitSystem.imperial),
      size: kSmallPhone,
    );
    state('calendar-430', () => _calendar(_half), size: kMaxPhone);
    state('calendar-large-text', () => _calendar(_half), textScale: 2);
    state(
      'calendar-not-started',
      () => _calendar(_half, now: DateTime(2026, 12, 3, 8)),
    );
    state(
      'calendar-105-weeks-late',
      () => _calendar(_far(105), now: DateTime(2028, 11, 2, 8)),
    );
    state(
      'calendar-race-week-large-text',
      () => _calendar(_half, now: DateTime(2027, 2, 24, 8)),
      textScale: 2,
    );
    state(
      'calendar-old-plan',
      () => _calendar(_before2, now: DateTime(2027, 3, 4, 8)),
    );
    state('calendar-rhythm', () => _calendar(_rhythm));
  });

  group('the whole block', () {
    state('block', () => _block(_half));
    // The calendar's own changed week.
    state(
      'block-changed',
      () => _block(_half, weeks: <int, TrainingWeek>{6: _week(strength: true)}),
    );
    state('block-foot', () => _block(_half), scroll: 2000);
    state('block-miles', () => _block(_half, unit: UnitSystem.imperial));
    state('block-320', () => _block(_half), size: kSmallPhone);
    state('block-430', () => _block(_half), size: kMaxPhone);
    state('block-large-text', () => _block(_half), textScale: 1.6);
    state(
      'block-not-started',
      () => _block(_half, now: DateTime(2026, 12, 3, 8)),
    );
    state('block-horizon', () => _block(_horizon));
    state(
      'block-horizon-ready',
      () => _block(_planOf(_profile(dated: false, weekly: 45000)), ready: true),
    );
    state('block-rhythm', () => _block(_rhythm));
    state('block-60-weeks', () => _block(_far(60)));
    state('block-60-weeks-down', () => _block(_far(60)), scroll: 520);
    state('block-105-weeks', () => _block(_far(105)));
    state('block-105-weeks-320', () => _block(_far(105)), size: kSmallPhone);
    state(
      'block-105-weeks-open',
      () => _block(_far(105)),
      then: (tester) async {
        await tester.pump(const Duration(milliseconds: 1400));
        final more = find.textContaining('Show all');
        await tester.scrollUntilVisible(
          more,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(more);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
      },
    );
    state(
      'block-finished',
      () => _block(_before2, now: DateTime(2027, 3, 3, 8)),
      scroll: 2000,
    );
    state(
      'block-old-plan',
      () => _block(_before2, now: DateTime(2027, 2, 25, 8)),
      scroll: 2000,
    );
  });

  group('the arc', () {
    Widget arc(
      StoredPlan plan, {
      bool trial = true,
      UnitSystem unit = UnitSystem.metric,
    }) => _pushed(
      PlanArcScreen(
        skeleton: plan.skeleton,
        profile: trial ? plan.profile : _profile(trial: false),
        startDate: plan.startDate,
        onOpenWeek: (_) {},
        onReplacePlan: () {},
        unit: unit,
      ),
    );
    state('arc', () => arc(_half));
    state('arc-foot', () => arc(_half), scroll: 2000);
    state('arc-no-trial', () => arc(_half, trial: false));
    state('arc-miles', () => arc(_half, unit: UnitSystem.imperial));
    state('arc-60-weeks', () => arc(_far(60)));
    state('arc-105-weeks', () => arc(_far(105)));
  });

  group('a session', () {
    state(
      'brief-reps',
      () => _brief(_session(SessionKind.threshold, 8)),
      then: _open,
    );
    state(
      'brief-reps-320',
      () => _brief(_session(SessionKind.threshold, 8)),
      size: kSmallPhone,
      then: _open,
    );
    state(
      'brief-reps-large-text',
      () => _brief(_session(SessionKind.threshold, 8)),
      textScale: 1.6,
      then: _open,
    );
    state(
      'brief-easy-miles',
      () => _brief(
        _session(SessionKind.easy, 5, on: 6),
        day: 16,
        unit: UnitSystem.imperial,
      ),
      then: _open,
    );
    state(
      'brief-time-trial',
      () => _brief(_session(SessionKind.timeTrial, 8)),
      then: _open,
    );
    state('brief-rest', () => _brief(null, day: 15), then: _open);
    state(
      'brief-strength',
      () => _brief(
        const PlannedSession(
          weekday: 4,
          kind: SessionKind.strength,
          distanceMeters: 0,
        ),
      ),
      then: _open,
    );
    // A day already run before sessions had steps.
    state(
      'brief-no-steps',
      () => _brief(
        const PlannedSession(
          weekday: 2,
          kind: SessionKind.easy,
          distanceMeters: 6000,
        ),
        day: 12,
      ),
      then: _open,
    );
    state(
      'brief-no-trial-no-coach',
      () => _brief(
        const PlannedSession(
          weekday: 7,
          kind: SessionKind.long,
          distanceMeters: 16000,
        ),
        day: 17,
        trial: false,
        coach: false,
      ),
      then: _open,
    );
  });

  group('a week', () {
    final slot = _half.skeleton.weeks[5];
    Widget week(
      TrainingWeek week, {
      SkeletonWeek? of,
      int? focused,
      RaceDayEntry? race,
      bool adjust = true,
      UnitSystem unit = UnitSystem.metric,
    }) => _pushed(
      WeekDetailScreen(
        week: week,
        slot: of ?? slot,
        paces: _paces,
        focusedWeekday: focused,
        raceDay: race,
        profile: _half.profile,
        adaptation: adjust ? AdaptationService(client: _Client(null)) : null,
        unit: unit,
        weekStart: _half.dateFor(weekIndex: (of ?? slot).index, weekday: 1),
      ),
    );

    state('week-detail', () => week(_week(strength: true)));
    state('week-detail-focused', () => week(_week(), focused: 7));
    state(
      'week-detail-miles',
      () => week(_week(), focused: 4, unit: UnitSystem.imperial),
    );
    state(
      'week-detail-320',
      () => week(_week(), focused: 4),
      size: kSmallPhone,
    );
    state(
      'week-detail-large-text',
      () => week(_week(), focused: 4),
      textScale: 1.6,
    );
    state(
      'week-detail-provisional',
      () => week(_drawn(_half, 8), of: _half.skeleton.weeks[7], adjust: false),
    );
    state(
      'week-detail-no-steps',
      () => week(
        const TrainingWeek(
          skeletonIndex: 6,
          sessions: <PlannedSession>[
            PlannedSession(
              weekday: 2,
              kind: SessionKind.easy,
              distanceMeters: 6000,
            ),
            PlannedSession(
              weekday: 7,
              kind: SessionKind.long,
              distanceMeters: 16000,
            ),
          ],
        ),
      ),
    );
    state(
      'week-detail-race',
      () => week(
        _drawn(_half, 12),
        of: _half.skeleton.weeks.last,
        race: raceDayIn(_half, _half.skeleton.weeks.last),
        focused: 7,
      ),
    );
    state(
      'week-detail-race-320',
      () => week(
        _drawn(_half, 12),
        of: _half.skeleton.weeks.last,
        race: raceDayIn(_half, _half.skeleton.weeks.last),
        focused: 7,
      ),
      size: kSmallPhone,
      scroll: 2000,
    );
  });

  group('adjusting a week', () {
    TrainingWeek week(double tuesday, double saturday) => TrainingWeek(
      skeletonIndex: 6,
      sessions: <PlannedSession>[
        _session(SessionKind.easy, tuesday, on: 2),
        _session(SessionKind.threshold, 9),
        _session(SessionKind.easy, saturday, on: 6),
        _session(SessionKind.long, 14, on: 7),
      ],
    );
    final before = week(9, 8);
    final after = week(8, 9);

    Widget sheet(TrainingWeek? answer) => _over(
      (context) => showModalBottomSheet<TrainingWeek>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => WeekAdjustSheet(
          adaptation: AdaptationService(client: _Client(answer)),
          week: before,
          slot: _half.skeleton.weeks[5],
          profile: _half.profile,
        ),
      ),
    );

    Future<void> ask(WidgetTester tester) async {
      await _open(tester);
      await tester.enterText(
        find.byType(TextField),
        'Shorter on Tuesday, longer on Saturday',
      );
      await tester.tap(find.text('Ask the coach'));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Widget reasons() => _over((context) => AdjustReasonsSheet.show(context));
    state('adjust-reasons', reasons, then: _open);
    state('adjust-reasons-320', reasons, size: kSmallPhone, then: _open);
    state('adjust-reasons-large-text', reasons, textScale: 1.6, then: _open);

    state('adjust-ask', () => sheet(null), then: _open);
    state('adjust-failed', () => sheet(null), then: ask);
    state('adjust-proposal', () => sheet(after), then: ask);
  });
}
