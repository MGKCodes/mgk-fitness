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

  group('one given up on that lands after a later one', () {
    late _Rows rows;
    late DateTime now;

    setUp(() {
      rows = _Rows();
      now = DateTime(2026, 7, 29, 9, 30);
      var made = 0;
      plans = PlanRepository(
        store: store,
        backup: rows,
        now: () => now,
        newId: () => 'plan-${++made}',
      );
    });

    const profile = RunnerProfile(
      currentWeeklyMeters: 20000,
      longestRecentMeters: 8000,
      daysPerWeek: 3,
      availableWeekdays: <int>{1, 3, 6},
    );

    /// The next upload hangs past its time, and the ones after it go through.
    Completer<void> hangs() => rows.stuck = Completer<void>();

    Future<void> givenUpOn(WidgetTester tester) async {
      rows.stuck = null;
      await tester.pump(planPushTimeout);
      await tester.pump();
    }

    testWidgets('a plan', (tester) async {
      final slow = hangs();
      await plans.create(profile);
      await tester.pump();
      await plans.create(profile);
      await givenUpOn(tester);
      expect(rows.active, 'plan-2');

      slow.complete();
      await tester.pump();
      expect(rows.active, 'plan-2');
      expect((await plans.load())!.id, 'plan-2');
    });

    testWidgets('a changed week', (tester) async {
      final plan = await plans.create(profile);
      await tester.pump();
      final week = (await store.loadWeek(plan, 1))!;
      TrainingWeek of(double meters) => TrainingWeek(
        skeletonIndex: 1,
        sessions: <PlannedSession>[
          PlannedSession(
            weekday: week.runs.first.weekday,
            kind: SessionKind.easy,
            distanceMeters: meters,
          ),
        ],
      );
      final slow = hangs();
      await plans.saveRevisedWeek(plan, of(4000));
      await tester.pump();
      await plans.saveRevisedWeek(plan, of(6000));
      await givenUpOn(tester);
      expect(rows.weeks[1], 6000);

      slow.complete();
      await tester.pump();
      expect(rows.weeks[1], 6000);
    });

    testWidgets('a mark', (tester) async {
      final plan = await plans.create(profile);
      await tester.pump();
      now = plan.dateFor(
        weekIndex: 1,
        weekday: (await store.loadWeek(plan, 1))!.runs.first.weekday,
      );
      final slow = hangs();
      expect(await plans.markToday(plan, SessionStatus.completed), isTrue);
      await tester.pump();
      expect(await plans.markToday(plan, SessionStatus.skipped), isTrue);
      await givenUpOn(tester);
      expect(rows.status, SessionStatus.skipped);

      slow.complete();
      await tester.pump();
      expect(rows.status, SessionStatus.skipped);
    });

    testWidgets('a catch-up', (tester) async {
      final plan = await plans.create(profile);
      await tester.pump();
      final slow = hangs();
      plans.catchUp();
      await tester.pump();
      await plans.create(profile);
      await givenUpOn(tester);
      expect(rows.active, 'plan-2');

      slow.complete();
      await tester.pump();
      expect(rows.active, 'plan-2');
      expect((await plans.load())!.id, isNot(plan.id));
    });

    testWidgets('and two of those do not send each other round', (
      tester,
    ) async {
      await plans.create(profile);
      await tester.pump();
      final slow = hangs();
      plans
        ..catchUp()
        ..catchUp();
      await tester.pump(planPushTimeout);
      await tester.pump(planPushTimeout);
      await tester.pump();
      final before = rows.requests;
      slow.complete();
      await tester.pump(planPushTimeout);
      expect(rows.requests, before);
    });

    testWidgets('and one with its weeks behind it is looked at once', (
      tester,
    ) async {
      final slow = hangs();
      await plans.create(profile);
      await givenUpOn(tester);
      final before = rows.requests;
      slow.complete();
      await tester.pump(planPushTimeout);
      expect(rows.active, 'plan-1');
      // Its weeks were refused if the plan they belong to was not there yet.
      expect(rows.requests, before + 1);
      await tester.pump(planPushTimeout * 4);
      expect(rows.requests, before + 1);
    });

    testWidgets('and one with nothing after it is not looked at', (
      tester,
    ) async {
      final plan = await plans.create(profile);
      await tester.pump();
      final slow = hangs();
      await plans.saveRevisedWeek(plan, (await store.loadWeek(plan, 1))!);
      await givenUpOn(tester);
      final before = rows.requests;
      slow.complete();
      await tester.pump(planPushTimeout);
      expect(rows.requests, before);
      expect(await store.unsent(plan), isEmpty);
    });

    testWidgets('nor sent for the next account', (tester) async {
      final slow = hangs();
      await plans.create(profile);
      await tester.pump();
      await plans.create(profile);
      await givenUpOn(tester);
      final before = rows.requests;
      plans.accountChanged();
      slow.complete();
      await tester.pump(planPushTimeout);
      expect(rows.requests, before);
    });
  });
}

/// The server as the rows it is left with. A request sent while [stuck] writes
/// them when that is completed, however late.
class _Rows implements PlanBackup {
  Completer<void>? stuck;
  int requests = 0;

  String? active;
  final Map<int, double> weeks = <int, double>{};
  SessionStatus? status;

  Future<void> _write(void Function() rows) async {
    requests++;
    await stuck?.future;
    rows();
  }

  @override
  Future<void> pushPlan(StoredPlan plan) => _write(() => active = plan.id);

  @override
  Future<void> pushWeek(
    StoredPlan plan,
    TrainingWeek week, {
    List<SessionMark> marks = const <SessionMark>[],
    bool onlyIfMissing = false,
  }) => _write(() => weeks[week.skeletonIndex] = week.volumeMeters);

  @override
  Future<void> pushStatus({
    required StoredPlan plan,
    required int weekIndex,
    required int weekday,
    required SessionStatus status,
    required DateTime? at,
  }) => _write(() => this.status = status);

  /// One request, for the whole of it.
  @override
  Future<void> catchUp(
    Future<PlanOnPhone?> Function() onPhone, {
    required bool Function() wanted,
    required Future<void> Function(Unsent change) sent,
  }) async {
    final phone = await onPhone();
    if (phone == null || !wanted()) return;
    await _write(() {
      active = phone.plan.id;
      for (final week in phone.weeks) {
        weeks[week.skeletonIndex] = week.volumeMeters;
      }
      for (final mark in phone.marks) {
        if (mark.at != null) status = mark.status;
      }
    });
    for (final change in phone.unsent) {
      await sent(change);
    }
  }
}
