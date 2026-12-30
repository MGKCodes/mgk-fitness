import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/domain/pace_model.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_steps.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/run_editor.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/domain/run_split.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The shell hands the coach the week and the last run, off the real database.
///
/// What the brief says is pinned in `the_brief_carries_the_training_test.dart`.
/// This is the wiring: that the shell reads it and passes it on, and that a
/// read which fails never costs the runner their question.
class _BriefCapturingChat implements CoachChatClient {
  final List<String> briefs = <String>[];

  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async {
    briefs.add(brief);
    return const ChatTurn(reply: 'Noted.');
  }
}

/// Reads the week until [broken], and counts who asked after that.
class _BreakingPlanStore extends DriftPlanStore {
  _BreakingPlanStore(super.db);

  bool broken = false;
  int refused = 0;

  @override
  Future<TrainingWeek?> loadWeek(StoredPlan plan, int weekNumber) {
    if (!broken) return super.loadWeek(plan, weekNumber);
    refused++;
    throw const PlanStoreException('unreadable');
  }
}

class _BrokenEditor extends RunEditor {
  _BrokenEditor({required super.db, super.now});

  int refused = 0;

  @override
  Future<List<RunSplit>> splitsOf(String runId) {
    refused++;
    throw StateError('unreadable');
  }

  @override
  Future<RunDraft?> draftOf(String runId) {
    refused++;
    throw StateError('unreadable');
  }
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  // The brief is written by the clock given to the shell, and this one stands
  // still at noon, so a run of these tests across midnight stays on one day. It
  // is noon of the real day because the rest of the shell reads the real clock,
  // and would close a plan whose race was long past.
  final real = DateTime.now();
  final today = DateTime(real.year, real.month, real.day);
  final now = DateTime(real.year, real.month, real.day, 12);

  /// A block three weeks old, with a threshold session on every day of the
  /// current week, so the day the test runs on does not matter.
  Future<void> aPlan(PlanStore store) async {
    final profile = RunnerProfile(
      goalDistanceMeters: 21097.5,
      eventDate: addDays(today, 70),
      currentWeeklyMeters: 38000,
      longestRecentMeters: 14000,
      daysPerWeek: 5,
      availableWeekdays: const <int>{1, 2, 4, 6, 7},
      timeTrialDistanceMeters: 5000,
      timeTrialDuration: const Duration(minutes: 22),
    );
    final plans = PlanRepository(store: store, now: () => addDays(today, -21));
    final plan = await plans.create(profile);
    await plans.saveRevisedWeek(
      plan,
      weekWithDerivedSteps(
        TrainingWeek(
          skeletonIndex: plan.weekIndexOn(now),
          sessions: <PlannedSession>[
            for (var d = 1; d <= 7; d++)
              PlannedSession(
                weekday: d,
                kind: SessionKind.threshold,
                distanceMeters: 10000,
              ),
          ],
        ),
        pacesFor(profile),
      ),
    );
  }

  /// A 3 km run on every day of this week so far. Today's has splits, an
  /// effort, a heart rate, calories and a route.
  Future<void> aWeekOfRuns() async {
    final editor = RunEditor(db: db, now: () => now);
    for (var d = 1; d <= today.weekday; d++) {
      final isLast = d == today.weekday;
      final id = await editor.add(
        RunDraft(
          startedAt: addDays(today, d - today.weekday),
          duration: const Duration(minutes: 18),
          distanceMeters: 3000,
          rpe: isLast ? 6 : null,
          avgHr: 151,
        ),
      );
      if (!isLast) continue;
      await (db.update(db.runs)..where((r) => r.id.equals(id))).write(
        const RunsCompanion(caloriesEst: Value(433), maxHr: Value(178)),
      );
      await db.replaceRunSplits(id, <RunSplitsCompanion>[
        for (var i = 1; i <= 3; i++)
          RunSplitsCompanion.insert(
            runId: id,
            seq: i,
            distanceM: 1000,
            durationS: 360 - i,
            avgHr: const Value(151),
          ),
      ]);
      await db.addRunPoint(
        RunPointsCompanion.insert(
          runId: id,
          seq: 1,
          lat: 51.2345,
          lng: -0.6789,
          accuracyM: 5,
          timestamp: today,
        ),
      );
    }
  }

  /// Opens the coach as a runner does, asks, and returns the brief that went.
  Future<String> ask(
    WidgetTester tester, {
    PlanStore? store,
    RunEditor? editor,
    void Function()? beforeAsking,
    DateTime Function()? clock,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final chat = _BriefCapturingChat();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          access: CoachAccess.subscribed,
          auth: FakeAuthRepository(signedIn: true, email: 'dev@mgkcodes.com'),
          historySource: DriftRunRepository(db).fetchRuns,
          chatClient: chat,
          now: clock ?? () => now,
          planStore: store ?? DriftPlanStore(db),
          runEditor: editor ?? RunEditor(db: db, now: () => now),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coach'));
    await tester.pumpAndSettle();
    beforeAsking?.call();
    await tester.enterText(find.byType(TextField), 'How am I doing?');
    await tester.tap(find.byIcon(Icons.arrow_upward).last);
    await tester.pumpAndSettle();

    expect(find.text('Noted.'), findsOneWidget);
    return chat.briefs.single;
  }

  testWidgets('the week, the splits and the effort go with the question', (
    tester,
  ) async {
    await aPlan(DriftPlanStore(db));
    await aWeekOfRuns();
    final brief = await ask(tester);

    expect(brief, contains('This week, day by day.'));
    expect('Threshold run, 10 km. '.allMatches(brief).length, 7);
    expect(brief, contains('then 5 × 1 km at '));
    expect(
      'They ran 3 km in 18:00 at 6:00 /km'.allMatches(brief).length,
      today.weekday,
    );
    expect(brief, contains('were 5:59, 5:58 and 5:57.'));
    expect(brief, contains('They put the effort at 6 out of 10.'));

    for (final never in <String>[
      '151',
      '178',
      '433',
      '51.2',
      '0.67',
      'heart',
      'calorie',
    ]) {
      expect(brief.toLowerCase(), isNot(contains(never)));
    }
  });

  testWidgets('with no plan, no splits and no effort it says less', (
    tester,
  ) async {
    await RunEditor(db: db, now: () => now).add(
      RunDraft(
        startedAt: today,
        duration: const Duration(minutes: 18),
        distanceMeters: 3000,
      ),
    );
    final brief = await ask(tester);

    expect(brief, startsWith('Their last run was today: 3 km at 6:00 /km.'));
    for (final absent in <String>['day by day', 'splits', 'effort', 'null']) {
      expect(brief, isNot(contains(absent)));
    }
  });

  testWidgets('a week that will not load does not stop the question', (
    tester,
  ) async {
    final store = _BreakingPlanStore(db);
    await aPlan(store);
    await aWeekOfRuns();
    final brief = await ask(
      tester,
      store: store,
      beforeAsking: () => store.broken = true,
    );

    expect(store.refused, greaterThan(0), reason: 'the brief never asked');
    expect(brief, isNot(contains('day by day')));
    expect(brief, contains('were 5:59, 5:58 and 5:57.'));
  });

  testWidgets('and neither does a run that will not', (tester) async {
    await aPlan(DriftPlanStore(db));
    await aWeekOfRuns();
    final editor = _BrokenEditor(db: db, now: () => now);
    final brief = await ask(tester, editor: editor);

    expect(editor.refused, 2, reason: 'the brief never asked');
    expect(brief, contains('This week, day by day.'));
    expect(brief, isNot(contains('splits')));
    expect(brief, isNot(contains('effort at')));
  });

  testWidgets('a question asked as Sunday turns is about one day', (
    tester,
  ) async {
    final store = DriftPlanStore(db);
    await aPlan(store);
    // A second before Monday the first time it is read, and Monday after.
    final monday = addDays(today, 8 - today.weekday);
    var reads = 0;
    final brief = await ask(
      tester,
      store: store,
      // Counted from the question: the shell reads the same clock to work out
      // Today when it opens, and those readings are not the brief's.
      beforeAsking: () => reads = 0,
      clock: () =>
          reads++ == 0 ? monday.subtract(const Duration(seconds: 1)) : monday,
    );

    expect(brief, contains('Today, Sunday: Threshold run, 10 km.'));
    expect(reads, 1);
  });
}
