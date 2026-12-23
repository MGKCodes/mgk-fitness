import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';

/// A server that answers when it is told to, or never.
class _Server implements PlanBackup {
  bool silent = false;

  /// The pushes that went out, and those that finished.
  final List<String> sent = <String>[];
  final List<String> kept = <String>[];
  final List<Completer<void>> waiting = <Completer<void>>[];

  Future<void> _push(String what) async {
    sent.add(what);
    if (silent) {
      final answer = Completer<void>();
      waiting.add(answer);
      await answer.future;
    }
    kept.add(what);
  }

  @override
  Future<void> pushPlan(StoredPlan plan) => _push('plan');

  @override
  Future<void> pushWeek(StoredPlan plan, TrainingWeek week) =>
      _push('week ${week.skeletonIndex}');

  @override
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required DateTime date,
    required SessionStatus status,
  }) => _push('status');
}

/// **Opening a week waited for its upload, with no time limit.** The week is
/// the phone's own (CLAUDE.md rule 1): it is there as soon as it is saved, and
/// the upload finishes behind it or does not.
void main() {
  late AppDatabase db;
  late DriftPlanStore store;
  late _Server server;
  late PlanRepository plans;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftPlanStore(db);
    server = _Server();
    plans = PlanRepository(
      store: store,
      backup: server,
      now: () => DateTime(2026, 7, 29, 9, 30),
    );
  });
  tearDown(() => db.close());

  /// Opens [index] with nothing but the time a read off the phone takes.
  Future<void> opens(WidgetTester tester, StoredPlan plan, int index) async {
    TrainingWeek? week;
    unawaited(
      plans.weekFor(plan, plan.skeleton.weeks[index - 1]).then((w) => week = w),
    );
    await tester.pump();
    expect(week?.skeletonIndex, index);
    expect(await store.loadWeek(plan, index), isNotNull);
  }

  Future<StoredPlan> aPlan(WidgetTester tester) async {
    final plan = await plans.create(
      RunnerProfile(
        goalDistanceMeters: 42195,
        eventDate: DateTime(2026, 11, 15),
        currentWeeklyMeters: 40000,
        longestRecentMeters: 18000,
        daysPerWeek: 4,
        availableWeekdays: const <int>{1, 2, 4, 6, 7},
      ),
    );
    await tester.pump();
    server
      ..silent = true
      ..sent.clear()
      ..kept.clear();
    return plan;
  }

  testWidgets('one the server never answers', (tester) async {
    final plan = await aPlan(tester);
    await opens(tester, plan, 5);
    expect(server.sent, <String>['week 5']);

    // Given up on, and the next one still goes.
    server.silent = false;
    await tester.pump(planPushTimeout);
    await opens(tester, plan, 6);
    await tester.pump();
    expect(server.kept, <String>['week 6']);
  });

  testWidgets('one that fails late', (tester) async {
    final plan = await aPlan(tester);
    await opens(tester, plan, 5);
    await tester.pump(planPushTimeout ~/ 2);
    server.waiting.single.completeError(Exception('no network'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    server.silent = false;
    await opens(tester, plan, 6);
    await tester.pump();
    expect(server.kept, <String>['week 6']);
  });

  testWidgets('one that fails after it was given up on', (tester) async {
    final plan = await aPlan(tester);
    await opens(tester, plan, 5);
    await tester.pump(planPushTimeout * 2);
    server.waiting.single.completeError(Exception('no network'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('one that succeeds late, and the next in its turn', (
    tester,
  ) async {
    final plan = await aPlan(tester);
    await opens(tester, plan, 5);
    await opens(tester, plan, 6);
    expect(server.sent, <String>['week 5'], reason: 'one at a time, in order');

    server.silent = false;
    await tester.pump(planPushTimeout ~/ 2);
    server.waiting.single.complete();
    await tester.pump();
    expect(server.kept, <String>['week 5', 'week 6']);
  });

  testWidgets('nor does a plan, a changed week or a mark', (tester) async {
    server.silent = true;
    StoredPlan? made;
    unawaited(
      plans
          .create(
            const RunnerProfile(
              currentWeeklyMeters: 20000,
              longestRecentMeters: 8000,
              daysPerWeek: 3,
              availableWeekdays: <int>{1, 3, 6},
            ),
          )
          .then((p) => made = p),
    );
    await tester.pump();
    final plan = made!;
    final week = (await store.loadWeek(plan, 1))!;

    var saved = false;
    unawaited(plans.saveRevisedWeek(plan, week).then((_) => saved = true));
    await tester.pump();
    expect(saved, isTrue);

    bool? marked;
    unawaited(
      plans.markToday(plan, SessionStatus.skipped).then((m) => marked = m),
    );
    await tester.pump();
    expect(marked, isNotNull);
    await tester.pump(planPushTimeout * 10);
  });
}
