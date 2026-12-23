import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/core/supabase/uploads.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_mirror.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_repository.dart';
import 'package:mgk_run/src/features/coaching/data/supabase_plan_backup.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_memory.dart';
import 'package:mgk_run/src/features/coaching/domain/plan_builder.dart';
import 'package:mgk_run/src/features/coaching/domain/runner_profile.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:mgk_run/src/features/coaching/domain/stored_plan.dart';
import 'package:mgk_run/src/features/history/data/reported_run_backup.dart';
import 'package:mgk_run/src/features/history/data/supabase_run_backup.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/data/supabase_unit_settings.dart';
import 'package:mgk_run/src/features/settings/data/unit_cache.dart';
import 'package:mgk_run/src/features/settings/domain/backup_health.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';

/// **An upload is for the account it was started for** (ADR-0035).
///
/// Each is several requests, and the account can change between any two. The
/// real client and real requests, each with the session it was sent in.
void main() {
  late AppDatabase db;
  late FakePostgrest server;
  late SupabaseClient client;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = await FakePostgrest.start();
    client = await server.client(userId: 'sam');
  });
  tearDown(() async {
    await client.dispose();
    await server.close();
    await db.close();
  });

  Future<void> run(String id, {int points = 1}) async {
    final at = DateTime.utc(2026, 12, 1, 7);
    await db.upsertRun(
      RunsCompanion.insert(
        id: id,
        startedAt: at,
        endedAt: Value(at.add(const Duration(minutes: 30))),
        durationS: 1800,
        distanceM: 5000,
        source: 'gps',
        type: 'outdoor',
      ),
    );
    await db.restoreRunPoints(<RunPointsCompanion>[
      for (var i = 0; i < points; i++)
        RunPointsCompanion.insert(
          runId: id,
          seq: i,
          lat: 1,
          lng: 1,
          accuracyM: 5,
          timestamp: at.add(Duration(seconds: i)),
        ),
    ]);
    await db.replaceRunSplits(id, <RunSplitsCompanion>[
      RunSplitsCompanion.insert(
        runId: id,
        seq: 0,
        distanceM: 1000,
        durationS: 360,
      ),
    ]);
  }

  /// Does [then] while the [nth] request that [matches] is being answered.
  void during(
    bool Function(PostgrestCall) matches,
    Future<void> Function() then, {
    int nth = 1,
  }) {
    var seen = 0;
    server.onCall = (call) async {
      if (!matches(call) || ++seen != nth) return;
      server.onCall = null;
      await then();
    };
  }

  bool Function(PostgrestCall) writeTo(String table) =>
      (call) => call.method != 'GET' && call.table == table;

  Future<void> samLeaves() => client.auth.signOut(scope: SignOutScope.local);

  Future<void> alexTakesOver() async {
    await samLeaves();
    await FakePostgrest.signIn(client, 'alex');
  }

  /// What was sent in any session but Sam's.
  List<String> notSams() => <String>[
    for (final call in server.calls)
      if (call.sentBy != 'sam' && call.table != 'logout')
        '$call by ${call.sentBy}',
  ];

  /// A push stopped part way says so by throwing, which its callers swallow.
  Future<void> settle(Future<Object?> push) async {
    try {
      await push;
    } catch (_) {}
  }

  group('a backfill', () {
    SupabaseRunBackup backup() => SupabaseRunBackup(db: db, client: client);

    for (final (String what, String table, int nth) in <(String, String, int)>[
      ('the run', 'runs', 1),
      ('its route', 'run_points', 1),
      ('its splits', 'run_splits', 1),
    ]) {
      test('stops when somebody else signs in during $what', () async {
        await run('run-1');
        await run('run-2');
        during(writeTo(table), alexTakesOver, nth: nth);
        await settle(backup().backfill());
        expect(notSams(), isEmpty);
      });
    }

    test('and while it is asking what the server holds', () async {
      await run('run-1');
      during((call) => call.method == 'GET', alexTakesOver);
      await settle(backup().backfill());
      expect(notSams(), isEmpty);
    });

    test('and when the same account comes back to an erased phone', () async {
      await run('run-1', points: 1200);
      during(writeTo('run_points'), () async {
        await samLeaves();
        await db.delete(db.runPoints).go();
        await FakePostgrest.signIn(client, 'sam');
      });
      await settle(backup().backfill());
      expect(server.calls.where(writeTo('run_points')), hasLength(1));
      expect(server.calls.where(writeTo('run_splits')), isEmpty);
    });

    test('and the next account starts its own', () async {
      await run('run-1');
      await run('run-2');
      during(writeTo('runs'), alexTakesOver);
      await settle(backup().backfill());
      server.calls.clear();
      // Alex has said the training here is theirs.
      expect(await backup().backfill(), 2);
      for (final call in server.calls.where((c) => c.method == 'POST')) {
        final rows = call.body is List
            ? call.body! as List
            : <Object?>[call.body];
        expect(call.sentBy, 'alex');
        expect(
          rows.map((r) => (r! as Map<String, Object?>)['user_id']).toSet(),
          <String>{'alex'},
        );
      }
    });
  });

  test(
    "a finished run's route does not follow it to the next account",
    () async {
      await run('run-1');
      final backup = SupabaseRunBackup(db: db, client: client);
      during(writeTo('runs'), alexTakesOver);
      // As the recorder sends them.
      await settle(backup.pushRun('run-1'));
      await settle(backup.pushTrace('run-1'));
      expect(notSams(), isEmpty);
    },
  );

  group('a plan', () {
    final profile = RunnerProfile(
      goalDistanceMeters: 21097.5,
      eventDate: DateTime(2027, 3, 7),
      currentWeeklyMeters: 30000,
      longestRecentMeters: 12000,
      daysPerWeek: 4,
      availableWeekdays: const <int>{2, 4, 6, 7},
    );
    final start = DateTime(2026, 12, 7);
    final plan = StoredPlan(
      id: 'plan-1',
      profile: profile,
      skeleton: buildSkeleton(profile, now: start),
      startDate: start,
    );

    for (final (String table, int nth) in <(String, int)>[
      ('plans', 1),
      ('plans', 2),
      ('plan_weeks', 1),
    ]) {
      test('stops when somebody else signs in during $table, $nth', () async {
        during(writeTo(table), alexTakesOver, nth: nth);
        await settle(SupabasePlanBackup(client: client).pushPlan(plan));
        expect(notSams(), isEmpty);
      });
    }

    test('and every change to rows already there says whose', () async {
      final backup = SupabasePlanBackup(client: client);
      await backup.pushPlan(plan);
      await backup.pushStatus(
        plan: plan,
        weekIndex: 1,
        weekday: 2,
        status: SessionStatus.completed,
        at: DateTime(2026, 12, 8),
      );
      final changes = server.calls.where((c) => c.method == 'PATCH').toList();
      expect(changes, hasLength(2));
      for (final call in changes) {
        expect(call.filter('user_id'), 'eq.sam', reason: '$call');
      }
    });
  });

  group("the coach's memory", () {
    late CoachMemoryRepository memory;
    setUp(() {
      memory = CoachMemoryRepository(
        store: DriftCoachMemoryStore(db),
        mirror: SupabaseCoachMemoryMirror(client: client),
      );
      server.rows['conversations'] = <Map<String, Object?>>[
        <String, Object?>{'id': 'talk-1'},
      ];
    });

    for (final (String what, bool Function(PostgrestCall) call)
        in <(String, bool Function(PostgrestCall))>[
          ('the conversation', writeTo('conversations')),
          ('the turn', writeTo('turns')),
          ('what there is to prune', (c) => c.method == 'GET'),
        ]) {
      test('stops when somebody else signs in during $what', () async {
        during(call, () async {
          await alexTakesOver();
          memory.accountChanged(); // as the shell says
        });
        await memory.appendTurn(
          conversationId: 'talk-1',
          role: CoachRole.user,
          text: 'My knee is sore.',
        );
        expect(notSams(), isEmpty);
      });
    }

    test('and a deletion says whose', () async {
      await memory.appendTurn(
        conversationId: 'talk-1',
        role: CoachRole.user,
        text: 'My knee is sore.',
      );
      final deletes = server.calls.where((c) => c.method == 'DELETE');
      expect(deletes, isNotEmpty);
      for (final call in deletes) {
        expect(call.filter('user_id'), 'eq.sam');
      }
    });
  });

  test('one that fails after its runner has left is not a failing backup '
      'for the next', () async {
    await run('run-1');
    final health = InMemoryBackupHealth();
    final backup = ReportedRunBackup(
      inner: SupabaseRunBackup(db: db, client: client),
      health: health,
    );
    during(writeTo('runs'), () async {
      await samLeaves();
      server.failing = true;
    });
    await expectLater(backup.pushRun('run-1'), throwsA(isA<UploadNotWanted>()));
    expect((await health.read()).lastFailedAt, isNull);
  });

  test("a deleted run is only ever the runner's own", () async {
    await SupabaseRunBackup(db: db, client: client).deleteRun('run-1');
    expect(server.calls.single.filter('user_id'), 'eq.sam');
  });

  test('the unit one runner chose is not the next one\'s', () async {
    final slow = _SlowCache();
    final saving = SupabaseUnitSettings(
      client: client,
      cache: slow,
    ).save(UnitSystem.imperial);
    await alexTakesOver();
    slow.written.complete();
    await saving;
    expect(notSams(), isEmpty);
    expect(server.calls.where((c) => c.table == 'user_settings'), isEmpty);
  });

  test('taking the backup away stops what was still going up', () async {
    await run('run-1');
    await run('run-2');
    final backup = SupabaseRunBackup(db: db, client: client);
    late Future<bool> erased;
    during(writeTo('runs'), () async {
      erased = BackupEraser(client: client).eraseAll();
      // Long enough for the eraser to get in first, if it does not wait.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(backup.backfill());
    expect(await erased, isTrue);

    final order = <String>[
      for (final call in server.calls)
        if (call.method != 'GET') '${call.method} ${call.table}',
    ];
    final firstDelete = order.indexWhere((c) => c.startsWith('DELETE'));
    expect(order.skip(firstDelete).where((c) => c.startsWith('POST')), isEmpty);
    expect(order.where((c) => c == 'POST runs'), hasLength(1));
    expect(
      server.answered.indexWhere((c) => c.startsWith('POST runs')),
      lessThan(server.answered.indexWhere((c) => c.startsWith('DELETE'))),
      reason: 'the one on its way lands before the rows are deleted',
    );
  });

  group('deleting the account', () {
    // The login can outlive the data, for Lift, so between the server's answer
    // and the sign-out the same account is still signed in.
    AccountDeleter deleter({bool fails = false}) =>
        DeleterThatStopsUploads(_Deleter(client, fails: fails), client: client);

    test('stops what was going up, and lets nothing up after', () async {
      await run('run-1');
      await run('run-2');
      final backup = SupabaseRunBackup(db: db, client: client);
      late Future<AccountDeletionResult> deleted;
      during(writeTo('runs'), () async {
        deleted = deleter().deleteAccount(scope: DeletionScope.runOnly);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await settle(backup.backfill());
      await deleted;
      await settle(backup.pushRun('run-1'));
      await settle(backup.pushTrace('run-1'));

      expect(server.answered.where((c) => c != 'GET runs'), <String>[
        'POST runs',
        'DELETE runs',
      ]);

      // The next account is not held to it.
      await alexTakesOver();
      expect(await backup.pushRun('run-1'), isTrue);
    });

    test('never deletes the account that signed in while it waited', () async {
      final landed = Completer<void>();
      final upload = Uploads.of(client).begin()!;
      unawaited(settle(upload.send(() => landed.future)));
      final deleting = expectLater(
        deleter().deleteAccount(scope: DeletionScope.everything),
        throwsA(isA<AccountDeletionException>()),
      );
      await alexTakesOver();
      landed.complete();
      await deleting;
      expect(server.calls.where((c) => c.method == 'DELETE'), isEmpty);
    });

    test('and one that failed leaves the backup working', () async {
      await run('run-1');
      await expectLater(
        deleter(fails: true).deleteAccount(scope: DeletionScope.runOnly),
        throwsA(isA<AccountDeletionException>()),
      );
      expect(
        await SupabaseRunBackup(db: db, client: client).pushRun('run-1'),
        isTrue,
      );
    });
  });
}

/// The server's side of deleting an account: the rows go, then it answers.
class _Deleter implements AccountDeleter {
  _Deleter(this.client, {this.fails = false});

  final SupabaseClient client;
  final bool fails;

  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async {
    if (fails) throw const AccountDeletionException('no');
    await client.schema('run').from('runs').delete().eq('user_id', 'sam');
    return const AccountDeletionResult(
      accountDeleted: false,
      retainedReason: 'other_app_data',
    );
  }
}

class _SlowCache implements UnitCache {
  final Completer<void> written = Completer<void>();

  @override
  Future<UnitSystem?> read() async => null;

  @override
  Future<void> write(UnitSystem unit) => written.future;
}
