import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_memory_drift_store.dart';
import 'package:mgk_run/src/features/coaching/data/drift_plan_store.dart';
import 'package:mgk_run/src/features/coaching/domain/session_status.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

import '../../support/before_schema_15.dart';

/// Schema 14 records what has been changed and not confirmed as sent
/// (ADR-0012). A phone upgrading from 13 keeps everything it holds, and starts
/// with nothing owed: no row on it says which uploads failed.
void main() {
  test('a schema 13 database upgrades with its plan as it was', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = Directory.systemTemp.createTempSync('schema14');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/run.sqlite');

    // Today's schema minus what schema 14 added, at version 13, with rows
    // written the way schema 13 wrote them.
    var db = AppDatabase(NativeDatabase(file));
    await db.allRuns();
    await db.customStatement('DROP TABLE unsent_changes');
    await dropSchema15(db);
    await db.customStatement('PRAGMA user_version = 13');
    await db.close();
    final raw = sqlite3.sqlite3.open(file.path)
      ..execute(
        'INSERT INTO plans (id, start_date, weeks, current_weekly_m, '
        'longest_recent_m, days_per_week, available_weekdays) '
        "VALUES ('plan-1', 1796601600, 1, 20000, 8000, 3, '1,3,6')",
      )
      ..execute(
        'INSERT INTO plan_weeks (plan_id, week_number, phase, target_volume_m, '
        "long_run_m) VALUES ('plan-1', 1, 'base', 20000, 8000)",
      )
      ..execute(
        'INSERT INTO plan_sessions (plan_id, week_number, weekday, '
        'scheduled_date, kind, target_distance_m, status, status_at) '
        "VALUES ('plan-1', 1, 1, 1796601600, 'easy', 5000, 'completed', "
        '1796637600)',
      )
      ..execute(
        'INSERT INTO coach_summaries (id, summary, updated_at) '
        "VALUES ('current', 'Runs before work.', 1796637600)",
      );
    raw.close();

    db = AppDatabase(NativeDatabase(file));
    addTearDown(() => db.close());
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, db.schemaVersion);

    final store = DriftPlanStore(db);
    final memory = DriftCoachMemoryStore(db);
    final plan = (await store.loadActivePlan())!;
    expect(plan.id, 'plan-1');
    expect((await store.loadWeek(plan, 1))!.runs.single.distanceMeters, 5000);
    expect((await store.marks(plan)).single.status, SessionStatus.completed);
    expect((await memory.loadSummary())!.text, 'Runs before work.');
    expect(await store.unsent(plan), isEmpty);
    expect(await memory.unsentSummary(), isNull);

    // And it records from here on.
    await db.setSessionStatus(
      planId: 'plan-1',
      weekNumber: 1,
      weekday: 1,
      status: 'skipped',
      statusAt: DateTime(2026, 12, 23),
    );
    expect(await store.unsent(plan), hasLength(1));
  });
}
