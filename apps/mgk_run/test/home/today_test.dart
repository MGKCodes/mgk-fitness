import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/race_day.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_effort.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_history.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/week_progress.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/home_tab.dart';
import 'package:mgk_run/src/features/home/presentation/home_week_strip.dart';
import 'package:mgk_run/src/features/home/presentation/today_coach_line.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

/// The Today tab: the session named with its steps, the coach's line, the
/// week's strip, and that all of it fits.
void main() {
  final thursday = DateTime(2027, 1, 14, 7);

  const profile = RunnerProfile(
    currentWeeklyMeters: 40000,
    longestRecentMeters: 18000,
    daysPerWeek: 5,
    availableWeekdays: <int>{1, 2, 3, 4, 5, 6, 7},
    timeTrialDistanceMeters: 5000,
    timeTrialDuration: Duration(minutes: 22),
  );
  final threshold = withDerivedSteps(
    const PlannedSession(
      weekday: DateTime.thursday,
      kind: SessionKind.threshold,
      distanceMeters: 8000,
    ),
    pacesFor(profile),
  );
  const slot = SkeletonWeek(
    index: 3,
    phase: Phase.build,
    volumeMeters: 35000,
    longRunMeters: 16000,
  );
  final week = TrainingWeek(
    skeletonIndex: 3,
    sessions: <PlannedSession>[
      const PlannedSession(
        weekday: DateTime.monday,
        kind: SessionKind.threshold,
        distanceMeters: 6000,
      ),
      const PlannedSession(
        weekday: DateTime.tuesday,
        kind: SessionKind.easy,
        distanceMeters: 6000,
      ),
      threshold,
      const PlannedSession(
        weekday: DateTime.sunday,
        kind: SessionKind.long,
        distanceMeters: 16000,
      ),
    ],
  );
  final lastRun = RunSummary(
    startedAt: DateTime(2027, 1, 12, 7),
    duration: const Duration(minutes: 36),
    distanceMeters: 6100,
  );

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(393, 852),
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget tab({
    MissedPrompt? missed,
    void Function(String)? onAskCoach,
    void Function(String)? onPutToCoach,
    int? daysToRace,
    VoidCallback? onOpenPlan,
  }) => HomeTab(
    onRecord: () {},
    onOpenPlan: onOpenPlan ?? () {},
    now: thursday,
    today: TodayView(
      slot: slot,
      session: threshold,
      status: SessionStatus.planned,
      heading: 'Today',
    ),
    thisWeek: week,
    ranMeters: const <int, double>{DateTime.tuesday: 6100},
    standing: const WeekStanding(
      ranMeters: 6100,
      plannedMeters: 36000,
      done: 1,
      sessions: 4,
    ),
    lastRun: lastRun,
    hasRuns: true,
    missed: missed,
    onAskCoach: onAskCoach,
    onPutToCoach: onPutToCoach,
    daysToRace: daysToRace,
    onAddTreadmillRun: () {},
  );

  group('the session', () {
    testWidgets('is headed by its reps, over the steps it is made of', (
      tester,
    ) async {
      await pump(tester, tab(onAskCoach: (_) {}));
      expect(find.text('Threshold run, 8 km'), findsOneWidget);
      // The headline, and the same reps as a row of the table.
      expect(find.text('4 \u00D7 1 km'), findsNWidgets(2));
      for (final row in <String>['Warm up', 'Jog after each', 'Cool down']) {
        expect(find.text(row), findsOneWidget);
      }
    });
  });

  // It was two things at the top corners of the photograph, the date and then
  // the countdown or the time of day. Sent back from the first phone that had
  // it: out of place, and "Evening" told the runner what their window had.
  group('the line over the session', () {
    testWidgets('is the date and the days left', (tester) async {
      await pump(tester, tab(daysToRace: 45));
      final line = find.textContaining('Thursday 14 January');
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).data, endsWith('45 days to go'));
      expect(find.text('Morning'), findsNothing);
    });

    testWidgets('is the date alone with nothing to count down to', (
      tester,
    ) async {
      await pump(tester, tab());
      expect(find.text('Thursday 14 January'), findsOneWidget);
      expect(find.text('Morning'), findsNothing);
      expect(find.textContaining('to go'), findsNothing);
    });

    testWidgets('sits on the session, not at the top of the photograph', (
      tester,
    ) async {
      await pump(tester, tab(daysToRace: 45));
      final date = tester.getRect(find.textContaining('Thursday 14 January'));
      final name = tester.getTopLeft(find.textContaining('Threshold run'));
      expect(name.dy - date.bottom, inInclusiveRange(0, 12));
      expect(date.left, name.dx);
    });
  });

  group('the coach’s line', () {
    test('is the first sentence of every session’s own purpose', () {
      for (final kind in SessionKind.values) {
        final line = todayCoachLine(
          PlannedSession(weekday: 1, kind: kind, distanceMeters: 5000),
        );
        expect(line, isNotEmpty);
        expect(effortFor(kind).purpose, startsWith(line));
        expect(line.substring(0, line.length - 1), isNot(contains('. ')));
      }
    });

    testWidgets('offers a question about the session, and asks nothing', (
      tester,
    ) async {
      final asked = <String>[];
      final offered = <String>[];
      await pump(tester, tab(onAskCoach: asked.add, onPutToCoach: offered.add));
      await tester.tap(find.text(todayCoachLine(threshold)));
      expect(offered, <String>['Tell me more about this threshold run.']);
      expect(asked, isEmpty);
    });

    testWidgets('gives way while the effort is explained, and comes back', (
      tester,
    ) async {
      // Opened, the effort says the same sentence the line does. Sent back
      // from the board on 29 December: it was on the screen twice.
      await pump(tester, tab(onAskCoach: (_) {}, onPutToCoach: (_) {}));
      final String line = todayCoachLine(threshold);
      expect(find.text(line), findsOneWidget);

      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();
      expect(find.text(line), findsNothing);
      expect(find.text(effortFor(threshold.kind).purpose), findsOneWidget);

      await tester.tap(find.byIcon(Icons.expand_less));
      await tester.pumpAndSettle();
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('is not there in a build with no coach', (tester) async {
      await pump(tester, tab());
      expect(find.byType(TodayCoachLine), findsNothing);
    });

    testWidgets('gives its place to a missed session', (tester) async {
      final asked = <String>[];
      await pump(
        tester,
        tab(
          onAskCoach: asked.add,
          onPutToCoach: (_) {},
          missed: missedPromptFor(
            week: week,
            weekStart: DateTime(2027, 1, 11),
            now: thursday,
            runs: <RunSummary>[lastRun],
            unit: UnitSystem.metric,
          ),
        ),
      );
      expect(find.byType(TodayCoachLine), findsNothing);
      await tester.tap(find.text('I ran it'));
      await tester.tap(find.text('Adjust'));
      expect(asked, hasLength(2));
    });
  });

  group('the week’s strip', () {
    Widget strip({TrainingWeek? of, VoidCallback? onOpenPlan}) => Scaffold(
      body: HomeWeekStrip(
        today: DateTime.thursday,
        unit: UnitSystem.metric,
        week: of,
        outcomes: of == null
            ? const <int, DayOutcome>{}
            : const <int, DayOutcome>{
                DateTime.monday: DayOutcome.missed,
                DateTime.tuesday: DayOutcome.done,
              },
        ranMeters: const <int, double>{DateTime.tuesday: 6100},
        onOpenPlan: onOpenPlan,
      ),
    );

    testWidgets('says what was run and what is to come', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, strip(of: week));
      expect(find.text('6.1'), findsOneWidget, reason: 'run, to a decimal');
      expect(find.text('8'), findsOneWidget, reason: 'today, as prescribed');
      expect(find.text('16'), findsOneWidget);
      expect(find.text('6'), findsNothing, reason: 'the missed day is quiet');

      for (final said in <String>[
        'Monday, .*, not run',
        r'Tuesday, ran, 6\.1 km',
        'Wednesday, nothing planned',
        'Thursday, today, .*, 8 km',
        'Sunday, .*, 16 km',
      ]) {
        expect(
          find.bySemanticsLabel(RegExp(said)),
          findsOneWidget,
          reason: said,
        );
      }
      handle.dispose();
    });

    group('in race week', () {
      // As a real one: easy, shorter each time, the day before off, and no
      // session on the race itself.
      const raceWeek = TrainingWeek(
        skeletonIndex: 16,
        sessions: <PlannedSession>[
          PlannedSession(
            weekday: DateTime.tuesday,
            kind: SessionKind.easy,
            distanceMeters: 6000,
          ),
          PlannedSession(
            weekday: DateTime.thursday,
            kind: SessionKind.easy,
            distanceMeters: 4000,
          ),
        ],
      );
      RaceOutlook raceOn(DateTime date, DateTime now) => raceOutlookFor(
        StoredPlan(
          id: 'race',
          profile: RunnerProfile(
            goalDistanceMeters: 21097.5,
            eventDate: date,
            currentWeeklyMeters: 40000,
            longestRecentMeters: 18000,
            daysPerWeek: 3,
            availableWeekdays: const <int>{2, 4, 7},
          ),
          skeleton: const PlanSkeleton(weeks: <SkeletonWeek>[slot]),
          startDate: DateTime(2027, 1, 11),
        ),
        now,
      )!;

      Future<void> pumpDay(
        WidgetTester tester,
        DateTime now, {
        DateTime? race,
        Map<int, double> ran = const <int, double>{},
        UnitSystem unit = UnitSystem.metric,
      }) => pump(
        tester,
        HomeTab(
          onRecord: () {},
          onOpenPlan: () {},
          now: now,
          unit: unit,
          today: TodayView(
            slot: slot,
            session: raceWeek.sessionOn(now.weekday),
            status: SessionStatus.planned,
            heading: 'Today',
            race: raceOn(race ?? DateTime(2027, 1, 17), now),
          ),
          thisWeek: raceWeek,
          ranMeters: ran,
        ),
      );

      final flag = find.byIcon(Icons.flag);

      testWidgets('the race is ahead', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpDay(tester, thursday);
        expect(flag, findsOneWidget);
        expect(find.text('21.1'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'Sunday, race day, 21\.1 km')),
          findsOneWidget,
        );
        handle.dispose();
      });

      testWidgets('the race is today', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpDay(tester, DateTime(2027, 1, 17, 7));
        expect(flag, findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'Sunday, today, race day, 21\.1 km')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('Sunday.*nothing planned')),
          findsNothing,
        );
        handle.dispose();
      });

      testWidgets('in miles, as the headline has it', (tester) async {
        await pumpDay(
          tester,
          DateTime(2027, 1, 17, 7),
          unit: UnitSystem.imperial,
        );
        expect(find.textContaining('13.1 mi'), findsOneWidget);
        expect(find.text('13.1'), findsOneWidget);
      });

      testWidgets('the race has been run', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpDay(
          tester,
          DateTime(2027, 1, 17, 14),
          ran: const <int, double>{DateTime.sunday: 21280},
        );
        expect(flag, findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp(r'Sunday, today, race day, ran 21\.3 km'),
          ),
          findsOneWidget,
        );
        handle.dispose();
      });

      testWidgets('it went by earlier this week', (tester) async {
        final handle = tester.ensureSemantics();
        await pumpDay(tester, thursday, race: DateTime(2027, 1, 13));
        expect(flag, findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('Wednesday, race day')),
          findsOneWidget,
        );
        expect(find.text('21.1'), findsNothing, reason: 'nothing recorded');
        handle.dispose();
      });

      testWidgets('it is in another week', (tester) async {
        await pumpDay(tester, thursday, race: DateTime(2027, 1, 19));
        expect(flag, findsNothing);
        await pumpDay(tester, thursday, race: DateTime(2027, 1, 10));
        expect(flag, findsNothing);
      });
    });

    testWidgets('without a plan it is the runs and nothing else', (
      tester,
    ) async {
      var opened = 0;
      await pump(tester, strip(onOpenPlan: () => opened++));
      expect(find.text('6.1'), findsOneWidget);
      expect(find.text('8'), findsNothing);
      await tester.tap(find.text('6.1'), warnIfMissed: false);
      expect(opened, 0, reason: 'there is no plan to open');
    });

    testWidgets('with one, it opens the plan', (tester) async {
      var opened = 0;
      await pump(tester, strip(of: week, onOpenPlan: () => opened++));
      await tester.tap(find.text('6.1'));
      await tester.pumpAndSettle();
      expect(opened, 1);
      expect(
        tester.getSize(find.byType(PressScale)).height,
        greaterThanOrEqualTo(44),
      );
    });
  });

  testWidgets('it fits the narrowest phone at large text, to the last row', (
    tester,
  ) async {
    const size = Size(320, 568);
    for (final scale in <double>[1, 1.6, 2]) {
      await pump(
        tester,
        tab(onAskCoach: (_) {}, onPutToCoach: (_) {}, daysToRace: 45),
        size: size,
        textScale: scale,
      );
      expect(tester.takeException(), isNull, reason: 'at $scale');
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'scrolled, at $scale');

      // The last thing on the page rests above the tabs, not under them.
      final context = tester.element(find.byType(HomeTab));
      expect(
        tester.getRect(find.text('Time')).bottom,
        lessThanOrEqualTo(size.height - IconTabBar.heightOf(context)),
        reason: 'at $scale',
      );
    }
  });

  testWidgets(
    'through the shell, the line opens the coach and the runner sends',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = DriftPlanStore(db);
      // Built a week ago, so this is its first week: there is a session today
      // whatever day the suite runs, and no past day it can call missed.
      await PlanRepository(
        store: store,
        now: () => DateTime.now().subtract(const Duration(days: 7)),
      ).create(
        RunnerProfile(
          goalDistanceMeters: 42195,
          eventDate: DateTime.now().add(const Duration(days: 112)),
          currentWeeklyMeters: 40000,
          longestRecentMeters: 18000,
          daysPerWeek: 7,
          availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
        ),
      );
      final chat = _Chat();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: HomeShell(
            aiConsent: InMemoryAiConsentStore.granted(),
            disclaimer: InMemoryDisclaimerStore(acknowledged: true),
            access: CoachAccess.subscribed,
            auth: FakeAuthRepository(
              signedIn: true,
              email: 'runner@example.com',
            ),
            historySource: () async => const <RunSummary>[],
            chatClient: chat,
            planStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(chat.asked, isEmpty, reason: 'drawing the line asks nothing');
      await tester.tap(find.byType(TodayCoachLine));
      await tester.pumpAndSettle();
      expect(chat.asked, isEmpty, reason: 'the question waits in the box');
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(chat.asked.single, startsWith('Tell me more about this '));
      expect(find.text('Noted.'), findsOneWidget);
    },
  );
}

class _Chat implements CoachChatClient {
  final List<String> asked = <String>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    asked.add(message);
    return const ChatTurn(reply: 'Noted.');
  }
}
