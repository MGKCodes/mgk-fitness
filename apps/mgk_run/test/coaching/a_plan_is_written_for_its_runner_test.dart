import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/data/plan_client.dart';
import 'package:mgk_run/src/features/coaching/data/plan_repository.dart';
import 'package:mgk_run/src/features/coaching/data/plan_service.dart';
import 'package:mgk_run/src/features/coaching/data/plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/coaching/domain/training_plan.dart';

/// Writes weeks, and thinks about each for as long as [thinking] says.
class _Planner implements PlanClient {
  Completer<void>? thinking;

  /// False for a week the model could not write, which asks for another try.
  bool able = true;
  int asked = 0;

  @override
  Future<PlanSkeleton?> proposeSkeleton({
    required RunnerProfile profile,
    List<String> violations = const <String>[],
  }) async {
    asked++;
    await thinking?.future;
    return null;
  }

  @override
  Future<TrainingWeek?> proposeWeek({
    required SkeletonWeek slot,
    required RunnerProfile profile,
    List<String> violations = const <String>[],
    int? raceWeekday,
  }) async {
    asked++;
    await thinking?.future;
    return able ? buildFallbackWeek(slot, profile) : null;
  }

  @override
  Future<TrainingWeek?> proposeAdaptation({
    required TrainingWeek week,
    required SkeletonWeek slot,
    required RunnerProfile profile,
    required String request,
  }) async => null;
}

/// Writes each upload under whoever is signed in when it is sent, as
/// `SupabasePlanBackup` does.
class _Server implements PlanBackup {
  String user = 'sam';
  Completer<void>? stuck;
  final List<String> kept = <String>[];

  Future<void> _push(String what) async {
    final under = user;
    await stuck?.future;
    kept.add('$what under $under');
  }

  @override
  Future<void> pushPlan(StoredPlan plan) => _push('plan');

  @override
  Future<void> pushWeek(
    StoredPlan plan,
    TrainingWeek week, {
    List<SessionMark> marks = const <SessionMark>[],
    bool onlyIfMissing = false,
  }) => _push('week ${week.skeletonIndex}');

  @override
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required SessionStatus status,
    required DateTime? at,
  }) => _push('status');

  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
  }) async {}
}

/// **What was asked for on behalf of one runner is not written for the next**
/// (ADR-0035). The model takes seconds and an upload up to half a minute, and
/// the account can change, or the phone be erased, in either.
void main() {
  late AppDatabase db;
  late DriftPlanStore store;
  late _Planner planner;
  late _Server server;
  late PlanRepository plans;
  late DateTime now;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    store = DriftPlanStore(db);
    planner = _Planner();
    server = _Server();
    now = DateTime(2026, 12, 7, 9);
    plans = PlanRepository(
      store: store,
      backup: server,
      generator: PlanService(client: planner, now: () => now),
      now: () => now,
    );
  });
  tearDown(() => db.close());

  final profile = RunnerProfile(
    goalDistanceMeters: 21097.5,
    eventDate: DateTime(2027, 3, 7),
    currentWeeklyMeters: 30000,
    longestRecentMeters: 12000,
    daysPerWeek: 4,
    availableWeekdays: const <int>{2, 4, 6, 7},
    injuryNotes: 'left knee',
  );

  Future<void> erase() => db.transaction(() async {
    for (final table in db.allTables.toList().reversed) {
      await db.delete(table).go();
    }
  });

  /// A plan in its first week, with the model thinking about the third.
  Future<(StoredPlan, Future<bool>)> lookingAhead() async {
    final plan = await plans.create(profile);
    await plans.pushesSettled;
    now = DateTime(2026, 12, 22, 9);
    planner
      ..asked = 0
      ..thinking = Completer<void>();
    final wrote = plans.lookAhead(plan);
    await pumpEventQueue();
    expect(planner.asked, 1);
    return (plan, wrote);
  }

  test('a plan the model was still writing is not saved', () async {
    planner.thinking = Completer<void>();
    final made = plans.create(profile);
    unawaited(made.then<void>((_) {}, onError: (_) {}));
    await pumpEventQueue();
    plans.accountChanged();
    planner.thinking!.complete();

    await expectLater(made, throwsA(isA<PlanStoreException>()));
    expect(await store.loadActivePlan(), isNull);
    expect(planner.asked, 1, reason: 'not tried again as somebody else');
    expect(server.kept, isEmpty);
  });

  test('nor does one replace the plan already there', () async {
    final before = await plans.create(profile);
    planner.thinking = Completer<void>();
    final made = plans.create(profile);
    unawaited(made.then<void>((_) {}, onError: (_) {}));
    await pumpEventQueue();
    plans.accountChanged();
    planner.thinking!.complete();

    await expectLater(made, throwsA(isA<PlanStoreException>()));
    expect((await store.loadActivePlan())!.id, before.id);
  });

  test('nor is the week ahead', () async {
    final (plan, wrote) = await lookingAhead();
    plans.accountChanged();
    planner.thinking!.complete();
    expect(await wrote, isFalse);
    expect(await store.loadWeek(plan, 3), isNull);
  });

  test('and it is not asked for again', () async {
    planner.able = false;
    final (_, wrote) = await lookingAhead();
    plans.accountChanged();
    planner.thinking!.complete();
    expect(await wrote, isFalse);
    expect(planner.asked, 1);
  });

  test('a week of a plan that is no longer here is not kept', () async {
    // The rows go before anybody is told, so the plan is looked for too.
    final (_, wrote) = await lookingAhead();
    await erase();
    planner.thinking!.complete();
    expect(await wrote, isFalse);
    expect(await db.select(db.planSessions).get(), isEmpty);
  });

  test('nothing is written once the shell has gone', () async {
    final plan = await plans.create(profile);
    plans.dispose();
    await expectLater(
      plans.saveRevisedWeek(plan, (await store.loadWeek(plan, 1))!),
      throwsA(isA<PlanStoreException>()),
    );
    // A screen still reading is answered, and leaves nothing behind.
    final slot = plan.skeleton.weeks[4];
    expect((await plans.weekFor(plan, slot)).skeletonIndex, 5);
    expect(await store.loadWeek(plan, 5), isNull);
  });

  test(
    'an upload waiting its turn does not go under the next account',
    () async {
      server.stuck = Completer<void>();
      await plans.create(profile);
      await pumpEventQueue();
      plans.accountChanged();
      server.user = 'alex';
      server.stuck!.complete();
      await plans.pushesSettled;
      expect(server.kept, <String>['plan under sam']);
    },
  );
}
