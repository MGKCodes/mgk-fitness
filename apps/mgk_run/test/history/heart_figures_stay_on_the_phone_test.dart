import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:mgk_run/src/features/history/data/supabase_restore.dart';
import 'package:mgk_run/src/features/history/data/supabase_run_backup.dart';
import 'package:mgk_run/src/features/settings/domain/backup_consent.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_postgrest.dart';

/// **What the live workout measured is not backed up.** The runner has not been
/// told it would be (docs/run-2.0.0.md, package R1), and the server has nowhere
/// to put it, so sending it would also fail the whole run.
void main() {
  late AppDatabase db;
  late FakePostgrest server;
  late SupabaseClient client;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    server = await FakePostgrest.start();
    client = await server.client(userId: 'runner');
  });
  tearDown(() async {
    await client.dispose();
    await server.close();
    await db.close();
  });

  Future<void> aMeasuredRun() async {
    await db.upsertRun(
      RunsCompanion.insert(
        id: 'run-1',
        startedAt: DateTime.utc(2026, 12, 1, 7),
        endedAt: Value(DateTime.utc(2026, 12, 1, 8)),
        durationS: 3600,
        distanceM: 10000,
        source: 'gps',
        type: 'outdoor',
      ),
    );
    await db.replaceRunSplits('run-1', <RunSplitsCompanion>[
      RunSplitsCompanion.insert(
        runId: 'run-1',
        seq: 1,
        distanceM: 1000,
        durationS: 360,
      ),
    ]);
    await db.recordRunHeart(
      runId: 'run-1',
      averageBpm: 98765,
      maximumBpm: 98766,
      activeKilocalories: 98767,
      splitBpm: const <int, int>{1: 98768},
    );
  }

  test('neither the run nor its splits carry it', () async {
    await aMeasuredRun();
    final backup = SupabaseRunBackup(db: db, client: client);
    expect(await backup.pushRun('run-1'), isTrue);
    await backup.pushTrace('run-1');
    await backup.backfill();

    final sent = <PostgrestCall>[
      for (final call in server.calls)
        if (call.method == 'POST') call,
    ];
    expect(sent.map((c) => c.table), containsAll(['runs', 'run_splits']));
    for (final call in sent) {
      final body = jsonEncode(call.body);
      expect(body, isNot(contains('9876')), reason: call.table);
      expect(body, isNot(contains('heart')), reason: call.table);
      expect(body, isNot(contains('energy')), reason: call.table);
      if (call.table == 'runs' || call.table == 'run_splits') {
        // The columns that do go up are there, and empty.
        expect(body, contains('"avg_hr":null'));
      }
    }
  });

  test('a restored run has no figures, and a restore clears none', () async {
    server.rows.addAll(<String, List<Map<String, Object?>>>{
      'runs': <Map<String, Object?>>[
        for (final id in <String>['run-1', 'run-2'])
          <String, Object?>{
            'id': id,
            'started_at': '2026-12-01T07:00:00Z',
            'duration_s': 3600,
            'distance_m': 10000,
            'source': 'gps',
            'type': 'outdoor',
          },
      ],
    });
    await aMeasuredRun();
    await SupabaseRestore(
      db: db,
      consent: InMemoryBackupConsent(BackupConsent.granted),
      client: client,
    ).restoreAll();

    final runs = DriftRunRepository(db);
    expect((await runs.runDetail('run-2'))!.heart, isNull);
    expect((await runs.runDetail('run-1'))!.heart!.splitBpm, hasLength(1));
  });
}
