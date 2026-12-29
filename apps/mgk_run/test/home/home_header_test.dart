import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_shape.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_labels.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';

/// The top of Home used to be the time of day — the one line on the screen a
/// runner already knew before they opened it — while what they were training
/// for lived a tab away. These pin the swap.
/// Three weeks ago, so the plan is under way on whatever day the suite runs.
/// A plan starts on the coming Monday (ADR-0034) and asks nothing of the days
/// before it, so one built "today" is a runner with no session yet on six days
/// of the week out of seven.
DateTime _underWay() => DateTime.now().subtract(const Duration(days: 21));

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  // The race is 112 days on by the calendar. 112 lots of 24 hours is not the
  // same thing: late in the evening, across a clock change, it is day 113.
  RunnerProfile marathoner() {
    final now = DateTime.now();
    return RunnerProfile(
      goalDistanceMeters: 42195,
      eventDate: DateTime(now.year, now.month, now.day + 112),
      currentWeeklyMeters: 40000,
      longestRecentMeters: 18000,
      daysPerWeek: 5,
      availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
    );
  }

  /// A parkrun habit: no goal, no date, so its weeks repeat (ADR-0011).
  RunnerProfile parkrunner() => const RunnerProfile(
    currentWeeklyMeters: 5000,
    longestRecentMeters: 5000,
    daysPerWeek: 1,
    availableWeekdays: <int>{DateTime.saturday},
    commitments: <PlanCommitment>[
      PlanCommitment(
        weekday: DateTime.saturday,
        distanceMeters: 5000,
        label: 'parkrun',
      ),
    ],
  );

  final greetings = <String>['Morning', 'Afternoon', 'Evening'];

  Future<void> pump(WidgetTester tester, {RunnerProfile? profile}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = DriftPlanStore(db);
    if (profile != null) {
      await PlanRepository(store: store, now: _underWay).create(profile);
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          // Already agreed, and the disclaimer already read: what the coach
          // asks before it sends anything is pinned in
          // the_coach_asks_before_anything_leaves_test.dart.
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          auth: FakeAuthRepository(
            signedIn: true,
            email: 'dev@mgkfitness.mgkcodes.com',
          ),
          historySource: () async => const [],
          planStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Home does not repeat the heading the Plan tab carries', (
    tester,
  ) async {
    await pump(tester, profile: marathoner());

    // The goal, the countdown and the week number are the Plan tab's heading,
    // word for word, one tap away — and there they are load-bearing, because
    // tapping them opens the block. Here they were repetition.
    //
    // Three versions of this header tried to make that fact earn its place:
    // the goal at display size, then goal-countdown-position on one quiet
    // line. What none of them noticed is that the fact was not the problem.
    expect(find.textContaining('Marathon'), findsNothing);
    expect(find.textContaining('days · week'), findsNothing);

    // What Today says instead: the date, and how long is left, on one line
    // over the session. Never the goal's name and never the week's number.
    final now = DateTime.now();
    // One piece of text over the session: the date, then the countdown. On
    // one line where they fit, and in the test's wide letters they do not.
    final line = find.textContaining(dayAndLongDate(now));
    expect(line, findsOneWidget);
    expect(tester.widget<Text>(line).data, endsWith('112 days to go'));
    expect(greetings.where((g) => find.text(g).evaluate().isNotEmpty), isEmpty);
  });

  testWidgets("and it does not repeat a rhythm's heading either", (
    tester,
  ) async {
    // A parkrunner has no countdown, so the old header read "Your parkrun
    // week" — which is also exactly what the Plan tab says.
    await pump(tester, profile: parkrunner());

    expect(find.textContaining('Your parkrun week'), findsNothing);
    // The date alone. The time of day used to stand where a countdown would,
    // at the far corner of the photograph, and was sent back from the first
    // phone that showed it: "Evening" tells a runner what their window has.
    expect(find.text(dayAndLongDate(DateTime.now())), findsOneWidget);
    expect(greetings.where((g) => find.text(g).evaluate().isNotEmpty), isEmpty);
  });

  testWidgets('with no plan there is genuinely nothing to count down to', (
    tester,
  ) async {
    await pump(tester);

    // The date, and no greeting beside it.
    expect(find.text(dayAndLongDate(DateTime.now())), findsOneWidget);
    expect(greetings.where((g) => find.text(g).evaluate().isNotEmpty), isEmpty);
  });

  testWidgets('Home never explains the app — that moved to the Plan tab', (
    tester,
  ) async {
    // "How this works" belongs where the runner it is written for actually is:
    // someone with no plan opens Plan to get one.
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          auth: FakeAuthRepository(
            signedIn: true,
            email: 'dev@mgkfitness.mgkcodes.com',
          ),
          historySource: () async => <RunSummary>[
            RunSummary(
              startedAt: DateTime.now().subtract(const Duration(days: 2)),
              duration: const Duration(minutes: 30),
              distanceMeters: 6000,
            ),
          ],
          planStore: DriftPlanStore(db),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // **No plan-shaped hole.** This used to assert `No plan yet` was the
    // headline of the today card, which was the counter-signal ADR-0019 names
    // in as few words as it is possible to put it: a free screen headed with
    // the name of the thing the runner has not bought. Today is answered off
    // the log now — they last ran two days ago, so today has no run in it yet.
    expect(find.text('No plan yet'), findsNothing);
    expect(find.text('No run yet today'), findsOneWidget);
    expect(find.text('A plan built round your week'), findsNothing);
  });

  testWidgets('today says how to run it, not only how far', (tester) async {
    // **Seven days a week**, so today is a session whatever day the suite runs
    // on. It used to use the five-day profile with the note "every weekday is
    // available, so today is a session" — which confused *available* with
    // *prescribed*: five runs across seven days leaves two rest days, and the
    // test duly failed the first time it ran on one of them.
    await pump(
      tester,
      profile: RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime.now().add(const Duration(days: 112)),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 7,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
    );

    expect(find.textContaining('km'), findsWidgets);
    // The effort cue that used to be two taps into the Coach tab. Which one
    // depends on the day, so this asserts that one of them is present.
    final cues = <String>[
      'conversational the whole way',
      'easy effort, longer distance',
      'comfortably hard, an hour’s worth',
      'slower than feels natural',
      'as hard as you can hold',
      'whatever your session calls for',
    ];
    expect(
      cues.where((c) => find.text(c).evaluate().isNotEmpty),
      isNotEmpty,
      reason: 'today should carry its effort, whichever session it is',
    );
  });

  testWidgets('a strength day is not called a rest day', (tester) async {
    // `runs` filters to running, so a day carrying only strength came back null
    // and Home said "Rest day · Nothing scheduled" over it — while the Coach
    // tab, reading the same stored week, listed Strength on that day.
    //
    // **Read back from disk.** This used to compare the week as the builder
    // handed it over with today's card, and both only ever saw a week still in
    // memory. The store wrote runs and nothing else, so from the second read
    // on every strength day was rest, and this test could not see it. It also
    // asked about whatever weekday the suite ran on; it now asks about every
    // strength day of the week, from a plan already under way.
    final store = DriftPlanStore(db);
    final plan = await PlanRepository(store: store, now: _underWay).create(
      RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime.now().add(const Duration(days: 112)),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 3,
        strengthDaysPerWeek: 2,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
    );
    final monday = mondayOf(DateTime.now());
    final slot = plan.weekOn(monday);

    Set<int> gymDays(TrainingWeek w) => <int>{
      for (var d = 1; d <= 7; d++)
        if (w.runOn(d) == null && w.sessionOn(d) != null) d,
    };

    final built = await PlanRepository(store: store).weekFor(plan, slot);
    final stored = await PlanRepository(
      store: DriftPlanStore(db),
    ).weekFor(plan, slot);
    expect(gymDays(built), hasLength(2), reason: 'the fixture has gym days');
    expect(gymDays(stored), gymDays(built), reason: 'and keeps them on disk');

    for (final day in gymDays(stored)) {
      final today = await PlanRepository(
        store: DriftPlanStore(db),
        now: () => addDays(monday, day - 1),
      ).today(plan);
      expect(today.session, isNull, reason: 'day $day has no run');
      expect(
        today.support?.kind,
        SessionKind.strength,
        reason: 'a day with support and no run must report the support',
      );
    }
  });

  /// No dev persona can reach this state — every seeded log runs each past day
  /// of the current week — so the card that exists *for* being behind has to be
  /// covered here rather than on a device.
  testWidgets(
    'a missed key session is raised, and both answers are sentences',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = DriftPlanStore(db);
      // Trains every day, so whatever weekday the suite runs on there is a
      // prescribed session behind today with no run against it.
      //
      // **Created three weeks ago.** A plan in its first week raises nothing,
      // because `startDate` is the Monday week 1 aligns to and nothing stored
      // says which day the runner actually committed — so a week-1 fixture
      // would be asserting a state the app deliberately stays quiet in.
      await PlanRepository(
        store: store,
        now: () => DateTime.now().subtract(const Duration(days: 21)),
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

      final chat = _SilentChat();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: HomeShell(
            aiConsent: InMemoryAiConsentStore.granted(),
            disclaimer: InMemoryDisclaimerStore(acknowledged: true),
            // Pinned, because this drives a coach hand-off and the coach is
            // the paid half (ADR-0030). It ran unpinned -- therefore `free` --
            // until 2026-09-04, when the gate moved into `_askCoach`: five
            // tests were exercising six ungated doors into the paid product,
            // which is how the hole survived review.
            access: CoachAccess.subscribed,
            auth: FakeAuthRepository(
              signedIn: true,
              email: 'dev@mgkfitness.mgkcodes.com',
            ),
            historySource: () async => const <RunSummary>[],
            chatClient: chat,
            planStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Monday is the one day with nothing behind it.
      if (DateTime.now().weekday == DateTime.monday) return;

      expect(find.textContaining('missed'), findsWidgets);
      expect(find.text('I ran it'), findsOneWidget);
      expect(find.text('Adjust'), findsOneWidget);

      // Neither button writes anything: both put a sentence to the coach.
      await tester.tap(find.text('I ran it'));
      await tester.pumpAndSettle();
      expect(chat.asked, hasLength(1));
      expect(chat.asked.single.toLowerCase(), contains('did run'));
    },
  );
  testWidgets('a runner with nothing gets a way out, not a dead end', (
    tester,
  ) async {
    await pump(tester);

    // This was a lone text link out to the Plan tab, which was defensible
    // while every runner was on their way to a plan. A plan is opted into now
    // (ADR-0019), so this screen is where most runners live and it says what
    // the app does with a run before there is one.
    expect(find.text('Once you run'), findsOneWidget);
    expect(
      find.textContaining('route, pace and splits'),
      findsOneWidget,
      reason: 'the free product has to be described, not implied',
    );

    // Still a way out, and still only a pointer — the explainer itself lives
    // on the Plan tab, and saying it in both places is how the coach note
    // ended up reading out its own charts (ADR-0017).
    expect(
      find.text('Training for something? See how plans work'),
      findsOneWidget,
    );
    expect(find.text('A plan built round your week'), findsNothing);
  });

  testWidgets('and it never sells the plan as though it were included', (
    tester,
  ) async {
    // Everything named on this card is free. A runner reading it has not been
    // offered a plan and must not be shown one as part of the furniture; the
    // only mention is the way out, which goes to the tab that sells it.
    await pump(tester);
    expect(find.textContaining('Totals, records'), findsOneWidget);
    expect(find.textContaining('coach that answers'), findsOneWidget);
  });

  testWidgets('and it goes once they have a plan', (tester) async {
    await pump(tester, profile: marathoner());
    expect(find.text('Once you run'), findsNothing);
  });

  /// Through the shell, not through the domain function directly — the first
  /// version of this fix passed its unit test and did nothing in the app,
  /// because the value the shell handed in could never trigger the guard.
  testWidgets('a plan built today does not open by listing failures', (
    tester,
  ) async {
    await pump(
      tester,
      profile: RunnerProfile(
        goalDistanceMeters: 21097.5,
        eventDate: DateTime.now().add(const Duration(days: 100)),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 7,
        availableWeekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      ),
    );

    // Seven sessions a week and no runs at all, so every past day of this week
    // would be a miss if the plan were entitled to claim them.
    expect(
      find.textContaining('missed this week'),
      findsNothing,
      reason: 'week one cannot say which of its days predate the plan',
    );
    expect(find.text('I ran it'), findsNothing);
  });
}

/// Answers nothing useful; these tests are about what reaches the coach.
class _SilentChat implements CoachChatClient {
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
