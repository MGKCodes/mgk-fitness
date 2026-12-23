import 'dart:async';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/history/data/supabase_restore.dart';
import 'package:mgk_run/src/features/history/data/supabase_run_backup.dart';
import 'package:mgk_run/src/features/legal/domain/account_deleter.dart';
import 'package:mgk_run/src/features/settings/data/backup_eraser.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';
import '../support/row_server.dart';

/// **A run is backed up when its route is, not when its row is.**
///
/// The catch-up at launch skipped every run whose row the server had. The row
/// goes first, so a route cut off after it was never finished, and a new phone
/// drew half a run.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late RowServer server;
  late SupabaseClient client;
  late SupabaseRunBackup backup;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = await RowServer.start();
    client = await server.client(userId: 'sam');
    backup = SupabaseRunBackup(db: db, client: client);
  });
  tearDown(() async {
    await client.dispose();
    await server.close();
    await db.close();
  });

  Future<void> run(String id, {int points = 1200, int splits = 5}) async {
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
          lat: 1 + i / 1e4,
          lng: 1,
          accuracyM: 5,
          timestamp: at.add(Duration(seconds: i)),
        ),
    ]);
    await db.replaceRunSplits(id, <RunSplitsCompanion>[
      for (var i = 0; i < splits; i++)
        RunSplitsCompanion.insert(
          runId: id,
          seq: i,
          distanceM: 1000,
          durationS: 360,
        ),
    ]);
  }

  Future<void> settle(Future<Object?> push) async {
    try {
      await push;
    } on Object {
      // Cut off, as asked.
    }
  }

  /// The next launch: what was missing goes up, once, and a new phone has it.
  Future<void> finishes({int runs = 1}) async {
    expect(server.held['run_splits'] ?? 0, lessThan(5 * runs));
    server
      ..onCall = null
      ..lost = null;
    expect(await backup.backfill(), greaterThan(0));
    expect(server.held, <String, int>{
      'runs': runs,
      'run_points': 1200 * runs,
      'run_splits': 5 * runs,
    });

    server.calls.clear();
    expect(await backup.backfill(), 0);
    expect(server.calls.map((c) => c.method), <String>['GET']);

    final phone = AppDatabase(NativeDatabase.memory());
    addTearDown(phone.close);
    await SupabaseRestore(
      db: phone,
      consent: InMemoryBackupConsent(BackupConsent.granted),
      client: client,
    ).restoreAll();
    expect(await phone.pointsForRun('run-1'), await db.pointsForRun('run-1'));
    expect(await phone.splitsForRun('run-1'), await db.splitsForRun('run-1'));
  }

  for (final (String what, String table, int nth) in <(String, String, int)>[
    ('before any of it', 'run_points', 1),
    ('part way through', 'run_points', 2),
    ('before its splits', 'run_splits', 1),
  ]) {
    test('a connection lost $what', () async {
      await run('run-1');
      var seen = 0;
      server.lost = (call) => call.table == table && ++seen >= nth;
      await settle(backup.pushRun('run-1'));
      await settle(backup.pushTrace('run-1'));
      await finishes();
    });
  }

  test('the same account signing out and back in part way', () async {
    await run('run-1');
    server.onCall = (call) async {
      if (call.table != 'run_points') return;
      server.onCall = null;
      await client.auth.signOut();
      await FakePostgrest.signIn(client, 'sam');
    };
    await settle(backup.backfill());
    await finishes();
  });

  test('a deletion started and then declined part way', () async {
    await run('run-1');
    await run('run-2');
    late Future<void> declined;
    server.onCall = (call) async {
      if (call.table != 'run_points') return;
      server.onCall = null;
      declined = settle(
        DeleterThatStopsUploads(
          _Declined(),
          client: client,
        ).deleteAccount(scope: DeletionScope.runOnly),
      );
    };
    await settle(backup.backfill());
    await declined;
    await finishes(runs: 2);
  });

  test('only what is missing goes up again', () async {
    await run('run-1');
    var seen = 0;
    server.lost = (call) => call.table == 'run_points' && ++seen == 2;
    await settle(backup.backfill());
    server.calls.clear();
    await backup.backfill();
    final sent = <int>[
      for (final call in server.calls)
        if (call.method == 'POST' && call.table == 'run_points')
          for (final point in call.body! as List<dynamic>)
            (point as Map<String, dynamic>)['seq'] as int,
    ];
    expect(sent, <int>[for (var i = 500; i < 1200; i++) i]);
  });

  for (final (String what, int points, int splits) in <(String, int, int)>[
    ('typed in, with no route', 0, 0),
    ('too short for a split', 300, 0),
    ('on a treadmill, with splits and no route', 0, 5),
    ('with everything', 1200, 5),
  ]) {
    test('a whole run is sent once: $what', () async {
      await run('run-1', points: points, splits: splits);
      expect(await backup.backfill(), 1);
      server.calls.clear();
      expect(await backup.backfill(), 0);
      expect(server.writes, isEmpty);
      expect(server.calls, hasLength(1));
    });
  }

  test(
    'a phone that holds less of a route than the server sends none',
    () async {
      // Only the last thirty routes come back with a restore.
      await run('run-1');
      await backup.backfill();
      await db.deleteRun('run-1');
      await run('run-1', points: 0, splits: 0);
      server.calls.clear();
      expect(await backup.backfill(), 0);
      expect(server.writes, isEmpty);
    },
  );
}

class _Declined implements AccountDeleter {
  @override
  Future<AccountDeletionResult> deleteAccount({
    required DeletionScope scope,
  }) async => throw const AccountDeletionException('declined');
}
