import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/history/data/drift_run_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

import '../../support/before_schema_15.dart';

/// Schema 15 adds what the live workout measured. A phone upgrading from 14
/// keeps its runs as they were, with no figures and no zeroes.
void main() {
  test('a schema 14 database upgrades, and its runs have no figures', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = Directory.systemTemp.createTempSync('schema15');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/run.sqlite');

    // Today's schema minus what schema 15 added, at version 14, with a run and
    // a split written the way schema 14 wrote them.
    var db = AppDatabase(NativeDatabase(file));
    await db.allRuns();
    await dropSchema15(db);
    await db.customStatement('PRAGMA user_version = 14');
    await db.close();
    sqlite3.sqlite3.open(file.path)
      ..execute(
        'INSERT INTO runs (id, started_at, ended_at, duration_s, distance_m, '
        "source, type, avg_hr, steps) VALUES ('old', 1791700000, 1791701800, "
        "1800, 5000, 'gps', 'outdoor', 150, 4200)",
      )
      ..execute(
        'INSERT INTO run_splits (run_id, seq, distance_m, duration_s) '
        "VALUES ('old', 1, 1000, 360)",
      )
      ..close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(() => db.close());
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, db.schemaVersion);

    final repository = DriftRunRepository(db);
    final run = (await repository.runDetail('old'))!;
    expect(run.distanceMeters, 5000);
    expect(run.duration, const Duration(minutes: 30));
    expect(run.steps, 4200);
    expect(run.avgHr, 150, reason: 'typed by the runner, and still theirs');
    expect(run.splits.single.duration, const Duration(minutes: 6));
    expect(run.heart, isNull);
    expect((await repository.fetchRuns()).single.heart, isNull);

    // And it can hold them from here on.
    await db.recordRunHeart(
      runId: 'old',
      averageBpm: 1,
      splitBpm: const <int, int>{1: 2},
    );
    final heart = (await repository.runDetail('old'))!.heart!;
    expect(heart.averageBpm, 1);
    expect(heart.maximumBpm, isNull);
    expect(heart.activeKilocalories, isNull);
    expect(heart.splitBpm, <int, int>{1: 2});
  });
}
