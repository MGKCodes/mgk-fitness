import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/coaching/presentation/plan_screen.dart';
import 'package:mgk_run/src/features/coaching/presentation/session_labels.dart';
import 'package:mgk_run/src/features/coaching/presentation/week_list.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/history/presentation/run_tile.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/home/presentation/home_tab.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/data/location_source.dart';
import 'package:mgk_run/src/features/recording/data/recording_run_recorder.dart';
import 'package:mgk_run/src/features/recording/domain/run_point.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';

class _Satellites implements LocationSource {
  final StreamController<RunPoint> _fixes =
      StreamController<RunPoint>.broadcast();

  @override
  Stream<RunPoint> get fixes => _fixes.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}

  void emit(RunPoint point) => _fixes.add(point);
  Future<void> dispose() => _fixes.close();
}

class _Chat implements CoachChatClient {
  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async => ChatTurn(
    reply: 'Here is what I would change.',
    intent: CoachIntent(kind: CoachIntent.adaptWeek, request: message),
  );
}

/// Takes a kilometre off the last run still to come, whatever day it is.
class _Shorter implements PlanClient {
  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async {
    final last = week.runs.reduce((a, b) => a.weekday > b.weekday ? a : b);
    return TrainingWeek(
      skeletonIndex: week.skeletonIndex,
      sessions: <PlannedSession>[
        for (final s in week.sessions)
          if (!identical(s, last))
            s
          else
            PlannedSession(
              weekday: s.weekday,
              kind: s.kind,
              distanceMeters: s.distanceMeters - 1000,
            ),
      ],
    );
  }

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

/// The Plan tab stays built while the runner is on another one, and it read
/// the log once, when it was made. A run recorded after that was in the log
/// and not on the week, and the next day it would have been a missed session.
void main() {
  late AppDatabase db;
  late _Satellites sky;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    sky = _Satellites();
  });
  tearDown(() async {
    await sky.dispose();
    await db.close();
  });

  /// Frames with real time between them: there is a database on the path.
  Future<void> settle(WidgetTester tester, [int frames = 8]) async {
    for (var i = 0; i < frames; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// The app over a plan three weeks in, with a run on every day.
  ///
  /// With [ranTheSession], today's run is as long as the session set for
  /// today, which is given back.
  Future<PlannedSession?> open(
    WidgetTester tester, {
    double? ranToday,
    bool ranTheSession = false,
  }) async {
    PlannedSession? set;
    tester.view
      ..physicalSize = const Size(420, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = DriftPlanStore(db);
    await tester.runAsync(() async {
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
          timeTrialDistanceMeters: 5000,
          timeTrialDuration: const Duration(minutes: 22),
        ),
      );
      if (ranTheSession) {
        final repo = PlanRepository(store: store);
        final plan = (await repo.load())!;
        final week = await repo.weekFor(plan, plan.weekOn(DateTime.now()));
        set = week.runOn(DateTime.now().weekday);
      }
      final double? ran = ranTheSession ? set!.distanceMeters : ranToday;
      if (ran != null) {
        await RunEditor(db: db).add(
          RunDraft(
            startedAt: DateTime.now().subtract(const Duration(minutes: 1)),
            distanceMeters: ran,
            // A run the phone recorded: one typed in keeps its own label.
            type: ranTheSession ? 'outdoor' : kTypeTreadmill,
            duration: const Duration(minutes: 30),
          ),
        );
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          access: CoachAccess.subscribed,
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          historySource: DriftRunRepository(db).fetchRuns,
          runEditor: RunEditor(db: db),
          recorderFactory: () => RecordingRunRecorder(source: sky, db: db),
          chatClient: _Chat(),
          planClient: _Shorter(),
          planStore: store,
          initialTab: HomeTabs.plan,
        ),
      ),
    );
    await settle(tester);
    return set;
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(
      find.descendant(of: find.byType(IconTabBar), matching: find.text(tab)),
    );
    await settle(tester, 4);
  }

  /// What the Plan tab's week has been given of the log, in metres.
  double ranOnPlan(WidgetTester tester) => tester
      .widget<WeekList>(find.byType(WeekList))
      .runs
      .fold<double>(0, (sum, RunSummary run) => sum + run.distanceMeters);

  Future<void> openTheRun(WidgetTester tester) async {
    await goTo(tester, 'Today');
    final row = find.textContaining('5.0');
    await tester.ensureVisible(row.last);
    await settle(tester, 2);
    await tester.tap(row.last);
    await settle(tester);
    await tester.tap(find.byTooltip('Edit run'));
    await settle(tester);
  }

  testWidgets('a run just recorded is on the week', (tester) async {
    await open(tester);
    expect(ranOnPlan(tester), 0);
    await goTo(tester, 'Today');

    await tester.tap(find.text('Start'));
    await settle(tester);
    await tester.tap(find.text('Start').last);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await settle(tester);
    final start = DateTime.now();
    for (var i = 0; i <= 12; i++) {
      sky.emit(
        RunPoint(
          latitude: 0,
          longitude: i * 0.001,
          accuracyMeters: 5,
          timestamp: start.add(Duration(seconds: i * 5)),
        ),
      );
    }
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Pause'));
    await settle(tester, 3);
    await tester.tap(find.widgetWithText(PillButton, 'Finish'));
    await settle(tester, 10);
    await tester.tap(find.widgetWithText(PillButton, 'Done'));
    await settle(tester);

    await goTo(tester, 'Plan');
    expect(ranOnPlan(tester), greaterThan(1000));
  });

  testWidgets('a run out of the log is named for the session it was', (
    tester,
  ) async {
    final PlannedSession set = (await open(tester, ranTheSession: true))!;
    await goTo(tester, 'You');
    final Finder row = find.byType(RunTile);
    // The log is the last thing on You, and its rows are built only as they
    // come near the screen. Without scrolling to it this passed on Tuesday
    // 29 December 2026 and found no row the next morning, with the run in
    // the log both times: the sections above it are not the same height
    // every day, and the test had been leaning on that.
    await tester.dragUntilVisible(
      row,
      find.ancestor(
        of: find.text('Lifetime'),
        matching: find.byType(CustomScrollView),
      ),
      const Offset(0, -300),
    );
    await tester.ensureVisible(row.first);
    await settle(tester, 2);
    await tester.tap(row.first);
    await settle(tester);

    expect(find.text('Run summary'), findsOneWidget);
    expect(find.textContaining(sessionName(set)), findsWidgets);
    expect(find.textContaining('Outdoor run'), findsNothing);
  });

  testWidgets('and one added by hand', (tester) async {
    await open(tester);
    await goTo(tester, 'Today');
    await tester.ensureVisible(find.text('Add a treadmill run'));
    await settle(tester, 2);
    await tester.tap(find.text('Add a treadmill run'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).at(0), '6');
    await tester.enterText(find.byType(TextField).at(1), '32:00');
    await tester.pump();
    await tester.tap(find.text('Add run'));
    await settle(tester);

    await goTo(tester, 'Plan');
    expect(ranOnPlan(tester), 6000);
  });

  testWidgets('one put right is right there too', (tester) async {
    await open(tester, ranToday: 5000);
    expect(ranOnPlan(tester), 5000);
    await openTheRun(tester);
    await tester.enterText(find.byType(TextField).at(0), '7');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    await goTo(tester, 'Plan');
    expect(ranOnPlan(tester), 7000);
  });

  testWidgets('and one deleted is gone from it', (tester) async {
    await open(tester, ranToday: 5000);
    expect(ranOnPlan(tester), 5000);
    await openTheRun(tester);
    await tester.tap(find.byTooltip('Delete this run'));
    await settle(tester, 4);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);

    await goTo(tester, 'Plan');
    expect(ranOnPlan(tester), 0);
  });

  testWidgets('a week the coach changed is the week shown', (tester) async {
    await open(tester);
    double planned() =>
        tester.widget<WeekList>(find.byType(WeekList)).week!.volumeMeters;
    final before = planned();
    await goTo(tester, 'Coach');
    await tester.enterText(find.byType(TextField), 'Make it a bit shorter');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await settle(tester);
    await tester.tap(find.text('Change it'));
    await settle(tester);

    await goTo(tester, 'Plan');
    expect(planned(), before - 1000);
  });

  testWidgets('and one changed on its own screen is the week on Today', (
    tester,
  ) async {
    await open(tester);
    HomeTab today() =>
        tester.widget<HomeTab>(find.byType(HomeTab, skipOffstage: false));
    final before = today().thisWeek!.volumeMeters;

    // As a day in the calendar opens it.
    final screen = tester.widget<PlanScreen>(find.byType(PlanScreen));
    final weekday = DateTime.now().weekday;
    screen.onOpenWeek!(screen.plan!.weekOn(DateTime.now()), weekday);
    await settle(tester);
    await tester.tap(find.byTooltip('Adjust this week'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'Make it a bit shorter');
    await tester.tap(find.text('Ask the coach'));
    await settle(tester);
    await tester.tap(find.text('Apply'));
    await settle(tester);
    expect(find.text('Week updated.'), findsOneWidget);
    await tester.pageBack();
    // Long enough for the line saying so to clear the tabs.
    await settle(tester, 20);

    await goTo(tester, 'Today');
    expect(today().thisWeek!.volumeMeters, before - 1000);
    expect(
      today().today!.session?.distanceMeters,
      today().thisWeek!.runOn(weekday)?.distanceMeters,
    );
  });
}
